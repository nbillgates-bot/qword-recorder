import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:rec_core/rec_core.dart';

import 'recorder.dart';

/// 平台层 MethodChannel 协议。
/// Android 实现：plugins/recorder_android；iOS 实现后续补充。
/// 两边必须保持同一套方法名和参数键，业务层不需要知道差异。
abstract final class RecorderChannels {
  static const method = MethodChannel('recorder/methods');
  static const events = EventChannel('recorder/events');
}

/// 真实录制器：把 Dart 侧调用转发给平台层。
///
/// 平台层回传的事件（统一为 Map）：
/// - `{'type': 'scan', 'raw': String, 'source': 'camera'|'hidScanner'}`
/// - `{'type': 'state', 'status': 'idle'|'previewing'|'recording'|'error'}`
/// - `{'type': 'barcodeBox', 'left': double, 'top': double, 'right': double,
///    'bottom': double, 'zoom': double}` 调试浮层用，坐标为归一化画面坐标
class PlatformRecorder implements Recorder {
  PlatformRecorder({Clock? clock}) : _clock = clock ?? DateTime.now;

  final Clock _clock;
  final _states = StreamController<RecorderState>.broadcast();
  final _scans = StreamController<ScanEvent>.broadcast();
  final _barcodes = StreamController<BarcodeBox>.broadcast();
  StreamSubscription<dynamic>? _events;
  RecorderState _current = const RecorderState();

  @override
  Stream<RecorderState> get states => _states.stream;

  @override
  Stream<ScanEvent> get scans => _scans.stream;

  /// 最近一次识别到的条码位置与变焦倍数，调试浮层使用。
  Stream<BarcodeBox> get barcodeBoxes => _barcodes.stream;

  @override
  RecorderState get current => _current;

  void _listenEvents() {
    _events ??= RecorderChannels.events.receiveBroadcastStream().listen((event) {
      if (event is! Map) return;
      switch (event['type']) {
        case 'scan':
          _scans.add(ScanEvent(
            raw: event['raw'] as String? ?? '',
            source: event['source'] == 'hidScanner'
                ? ScanSource.hidScanner
                : ScanSource.camera,
            at: _clock(),
          ));
        case 'state':
          final status = RecorderStatus.values
              .where((s) => s.name == event['status'])
              .firstOrNull;
          if (status != null) _emit(RecorderState(status: status));
        case 'barcodeBox':
          _barcodes.add(BarcodeBox(
            left: (event['left'] as num?)?.toDouble() ?? 0,
            top: (event['top'] as num?)?.toDouble() ?? 0,
            right: (event['right'] as num?)?.toDouble() ?? 0,
            bottom: (event['bottom'] as num?)?.toDouble() ?? 0,
            zoom: (event['zoom'] as num?)?.toDouble() ?? 1,
            boxWidth: (event['boxWidth'] as num?)?.toDouble() ?? 0,
            decoded: event['decoded'] == true,
            orientation: event['orientation'] as String? ?? '',
            framesWithout: (event['framesWithout'] as num?)?.toInt() ?? 0,
          ));
      }
    }, onError: (Object e) => _emit(
          RecorderState(status: RecorderStatus.error, failure: AppFailure(
            FailureCode.unknown,
            'event channel: $e',
          )),
        ));
  }

  void _emit(RecorderState s) {
    _current = s;
    _states.add(s);
  }

  @override
  Future<Result<void>> startPreview() async {
    _listenEvents();
    return _invoke('startPreview');
  }

  @override
  Future<Result<void>> startRecording(RecordingRequest request) async {
    _listenEvents();
    final res = await _invoke('startRecording', {
      'trackingNo': request.trackingNo,
      'kind': request.kind.name,
      'watermarkLines': request.watermarkLines,
      'quality': request.quality.name,
    });
    if (res.isOk) {
      _emit(RecorderState(
        status: RecorderStatus.recording,
        trackingNo: request.trackingNo,
        kind: request.kind,
        startedAt: _clock(),
      ));
    }
    return res;
  }

  @override
  Future<Result<void>> updateWatermark(List<String> lines) =>
      _invoke('setWatermark', {'watermarkLines': lines});

  /// 手电筒是常用操作，失败不该打断录制，所以这里不返回 Result，
  /// 只回传实际状态，界面按它更新图标。
  @override
  Future<bool> toggleTorch() => _torchCall('toggleTorch');

  @override
  Future<bool> setTorch(bool on) => _torchCall('setTorch', {'on': on});

  @override
  Future<List<String>> availableLenses() async {
    try {
      final list = await RecorderChannels.method
          .invokeMethod<List<dynamic>>('availableLenses');
      return (list ?? const []).cast<String>();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<bool> setLens(String lens) =>
      _torchCall('setLens', {'lens': lens});

  @override
  Future<bool> flipCamera() => _torchCall('flipCamera', const {});

  @override
  Future<void> setZoomFactor(double factor) async {
    await _invoke('setZoomFactor', {'factor': factor});
  }

  @override
  Future<(double, double)> zoomRange() async {
    try {
      final raw = await RecorderChannels.method
          .invokeMethod<Map<dynamic, dynamic>>('zoomRange');
      final min = (raw?['min'] as num?)?.toDouble() ?? 1.0;
      final max = (raw?['max'] as num?)?.toDouble() ?? 1.0;
      return (min, max);
    } on PlatformException {
      return (1.0, 1.0);
    } on MissingPluginException {
      return (1.0, 1.0);
    }
  }

  Future<bool> _torchCall(String method, [Map<String, Object?>? args]) async {
    try {
      final on = await RecorderChannels.method.invokeMethod<bool>(method, args);
      return on ?? false;
    } on PlatformException catch (e) {
      debugPrint('torch call failed: $e');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<Result<RecordingOutput>> stopRecording() async {
    try {
      final raw = await RecorderChannels.method
          .invokeMethod<Map<dynamic, dynamic>>('stopRecording');
      if (raw == null) {
        return const Err(AppFailure(FailureCode.io, 'no output'));
      }
      final started = _current.startedAt ?? _clock();
      _emit(const RecorderState(status: RecorderStatus.previewing));
      return Ok(RecordingOutput(
        segmentPaths: (raw['segmentPaths'] as List<dynamic>? ?? const [])
            .cast<String>(),
        segmentHashes: (raw['segmentHashes'] as List<dynamic>? ?? const [])
            .cast<String>(),
        sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
        startedAt: started,
        endedAt: _clock(),
      ));
    } on PlatformException catch (e) {
      return Err(AppFailure(FailureCode.io, e.message, e));
    }
  }

  /// 调试与优化用：手动设置变焦倍数（1.0 起）。
  Future<void> setZoom(double zoom) =>
      _invoke('setZoom', {'zoom': zoom}).then((_) {});

  /// 调试浮层开关：控制平台层是否回传条码框位置。
  Future<void> setDebugOverlay(bool enabled) =>
      _invoke('setDebugOverlay', {'enabled': enabled}).then((_) {});

  Future<Result<void>> _invoke(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    try {
      await RecorderChannels.method.invokeMethod<void>(method, args);
      return const Ok(null);
    } on PlatformException catch (e) {
      return Err(AppFailure(
        e.code == 'permission' ? FailureCode.permissionDenied : FailureCode.io,
        e.message,
        e,
      ));
    } on MissingPluginException catch (e) {
      return Err(AppFailure(FailureCode.unknown, 'no platform implementation', e));
    }
  }

  @override
  Future<void> dispose() async {
    await _events?.cancel();
    await _states.close();
    await _scans.close();
    await _barcodes.close();
  }
}

/// 检测到的条码框（归一化到 0~1 的画面坐标）与当时的变焦倍数。
final class BarcodeBox {
  const BarcodeBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.zoom,
    this.boxWidth = 0,
    this.decoded = false,
    this.orientation = '',
    this.framesWithout = 0,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;
  final double zoom;

  /// 检测框宽度（归一化到 0~1），未检测到时为 0。
  /// 显示它就能判断放大是否生效：放大后这个值应该变大。
  final double boxWidth;

  /// 这一帧是否真的读出了单号。
  final bool decoded;

  /// 实际能识别到条码的解析方向（up / right），用于确认旋转是否正确。
  final String orientation;

  /// 连续多少帧连条码框都没检测到。
  final int framesWithout;

  double get width => right - left;
  double get height => bottom - top;
  double get area => width * height;
}
