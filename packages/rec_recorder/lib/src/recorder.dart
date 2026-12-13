import 'package:rec_core/rec_core.dart';

enum ScanSource {
  /// 摄像头识别条码。
  camera,

  /// 蓝牙/USB 扫码枪（HID 键盘输入）。
  hidScanner,

  /// 手动输入。
  manual,
}

/// 一次扫码。raw 是原始内容，业务层负责规范化。
final class ScanEvent {
  const ScanEvent({required this.raw, required this.source, required this.at});

  final String raw;
  final ScanSource source;
  final DateTime at;
}

enum RecorderStatus { idle, previewing, recording, error }

/// 录制清晰度。码率等具体参数由各平台实现决定。
enum VideoQuality { p720, p1080 }

final class RecorderState {
  const RecorderState({
    this.status = RecorderStatus.idle,
    this.trackingNo,
    this.kind,
    this.startedAt,
    this.failure,
  });

  final RecorderStatus status;
  final String? trackingNo;
  final RecordingKind? kind;
  final DateTime? startedAt;
  final AppFailure? failure;

  bool get isRecording => status == RecorderStatus.recording;
}

/// 开始录制的参数。水印文字由业务层拼好，平台层只负责烧进画面。
final class RecordingRequest {
  const RecordingRequest({
    required this.trackingNo,
    required this.kind,
    required this.watermarkLines,
    this.quality = VideoQuality.p1080,
  });

  final String trackingNo;
  final RecordingKind kind;
  final List<String> watermarkLines;
  final VideoQuality quality;
}

/// 一次录制的产出：分段文件及其指纹。
final class RecordingOutput {
  const RecordingOutput({
    required this.segmentPaths,
    required this.segmentHashes,
    required this.sizeBytes,
    required this.startedAt,
    required this.endedAt,
  });

  final List<String> segmentPaths;
  final List<String> segmentHashes;
  final int sizeBytes;
  final DateTime startedAt;
  final DateTime endedAt;
}

/// 录制能力接口。iOS/Android/macOS/Windows 各有一个实现，业务层只认它。
abstract interface class Recorder {
  Stream<RecorderState> get states;

  /// 摄像头和扫码枪的扫码事件，录制中也会持续产生（用于自动切单）。
  Stream<ScanEvent> get scans;

  RecorderState get current;

  Future<Result<void>> startPreview();

  Future<Result<void>> startRecording(RecordingRequest request);

  /// 录制中替换烧进画面的水印文字。
  /// 先开录、后识别出单号时用：画面持续在录，只是从这一刻起水印带上单号。
  Future<Result<void>> updateWatermark(List<String> lines);

  Future<Result<RecordingOutput>> stopRecording();

  /// 切换手电筒，返回切换后的状态。设备没有手电筒时返回 false。
  Future<bool> toggleTorch();

  /// 设置手电筒开关，返回实际生效的状态。
  Future<bool> setTorch(bool on);

  /// 这台设备支持的焦段：ultraWide / wide / telephoto。
  /// 界面据此决定显示哪几个预设按钮——没有长焦的机型不该给个按不动的按钮。
  Future<List<String>> availableLenses();

  /// 切换焦段。这是用户主动选择，会改变录制画面。
  Future<bool> setLens(String lens);

  /// 前后摄像头翻转，返回切换后是否为前置（true = 前置）。
  ///
  /// 前置没有超广角/长焦，翻转后焦段会退回广角；识别面单仍然以后置为主，
  /// 前置主要用于补拍打包员本人或特殊情况。
  Future<bool> flipCamera();

  /// 按倍数设置变焦（手势缩放用）。会改变录制画面。
  Future<void> setZoomFactor(double factor);

  /// 当前设备可用的变焦范围。
  Future<(double min, double max)> zoomRange();

  Future<void> dispose();
}
