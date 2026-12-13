import 'dart:async';

import 'package:rec_core/rec_core.dart';

import 'recorder.dart';

/// 假录制器：UI 开发、演示和测试用。不碰相机，按真实接口的语义发事件。
class FakeRecorder implements Recorder {
  FakeRecorder({Clock? clock, this.bytesPerSecond = 600 * 1024})
      : _clock = clock ?? DateTime.now;

  final Clock _clock;
  final int bytesPerSecond;
  final _states = StreamController<RecorderState>.broadcast();
  final _scans = StreamController<ScanEvent>.broadcast();
  RecorderState _current = const RecorderState();

  @override
  Stream<RecorderState> get states => _states.stream;

  @override
  Stream<ScanEvent> get scans => _scans.stream;

  @override
  RecorderState get current => _current;

  void _emit(RecorderState s) {
    _current = s;
    _states.add(s);
  }

  /// 模拟一次扫码（演示时由“模拟扫码”按钮触发）。
  void simulateScan(String raw, {ScanSource source = ScanSource.camera}) =>
      _scans.add(ScanEvent(raw: raw, source: source, at: _clock()));

  @override
  Future<Result<void>> startPreview() async {
    if (_current.status == RecorderStatus.idle) {
      _emit(const RecorderState(status: RecorderStatus.previewing));
    }
    return const Ok(null);
  }

  @override
  Future<Result<void>> startRecording(RecordingRequest request) async {
    if (_current.isRecording) {
      return const Err(AppFailure(FailureCode.invalidInput, 'already recording'));
    }
    _emit(RecorderState(
      status: RecorderStatus.recording,
      trackingNo: request.trackingNo,
      kind: request.kind,
      startedAt: _clock(),
    ));
    watermarkLines = request.watermarkLines;
    return const Ok(null);
  }

  /// 假的手电筒状态，测试可断言。
  bool torchOn = false;

  @override
  Future<bool> toggleTorch() async => setTorch(!torchOn);

  @override
  Future<bool> setTorch(bool on) async {
    torchOn = on;
    return on;
  }

  /// 假实现固定给三档，测试和 UI 开发时能看到最全的界面。
  String lens = 'wide';

  @override
  Future<List<String>> availableLenses() async =>
      const ['ultraWide', 'wide', 'telephoto'];

  @override
  Future<bool> setLens(String value) async {
    lens = value;
    return true;
  }

  /// 假实现里翻转就是在前后置之间切，返回切换后是否为前置。
  bool frontCamera = false;

  @override
  Future<bool> flipCamera() async {
    frontCamera = !frontCamera;
    // 前置没有超广角/长焦，切过去时焦段退回广角，和后端行为保持一致。
    if (frontCamera) lens = 'wide';
    return frontCamera;
  }

  double zoomFactor = 1;

  @override
  Future<void> setZoomFactor(double factor) async {
    zoomFactor = factor;
  }

  @override
  Future<(double, double)> zoomRange() async => (1.0, 8.0);

  /// 当前水印行。开录时写入，之后可由 updateWatermark 替换。
  List<String> watermarkLines = const [];

  @override
  Future<Result<void>> updateWatermark(List<String> lines) async {
    watermarkLines = lines;
    return const Ok(null);
  }

  @override
  Future<Result<RecordingOutput>> stopRecording() async {
    final started = _current.startedAt;
    if (!_current.isRecording || started == null) {
      return const Err(AppFailure(FailureCode.invalidInput, 'not recording'));
    }
    final ended = _clock();
    final seconds = ended.difference(started).inSeconds.clamp(1, 1 << 20);
    _emit(const RecorderState(status: RecorderStatus.previewing));
    return Ok(RecordingOutput(
      segmentPaths: ['fake://${started.microsecondsSinceEpoch}.mp4'],
      segmentHashes: ['fake-${started.microsecondsSinceEpoch}'],
      sizeBytes: seconds * bytesPerSecond,
      startedAt: started,
      endedAt: ended,
    ));
  }

  @override
  Future<void> dispose() async {
    await _states.close();
    await _scans.close();
  }
}
