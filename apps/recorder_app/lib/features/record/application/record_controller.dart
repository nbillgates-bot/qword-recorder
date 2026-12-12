import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_recorder/rec_recorder.dart';

import '../../../app/providers.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_settings.dart';

/// 一进录制页就开录，后续全程自动，不需要人工点“开始”。
/// 单号是识别出来之后才补到水印上的，所以水印行允许为空。
enum RecordPhase {
  /// 相机启动中，还没开录。
  starting,

  /// 正在录，但还没读到面单，水印里暂时没有单号。
  awaitingCode,

  /// 正在录，单号已知。
  capturing,

  /// 当前没有在录（已经结束）。
  stopped,

  /// 相机或录制不可用。
  failed,
}

enum RecordNoticeType { saved, autoStopped, bound, invalidCode, failed }

/// 一次性提示。id 递增，页面据此判断是否是新提示。
final class RecordNotice {
  const RecordNotice(this.id, this.type, this.subject);

  final int id;
  final RecordNoticeType type;
  final String subject;
}

final class RecordSessionState {
  const RecordSessionState({
    required this.kind,
    this.phase = RecordPhase.starting,
    this.trackingNo,
    this.recorder = const RecorderState(),
    this.saved = const [],
    this.notice,
  });

  /// 下一段录像使用的模式。
  final RecordingKind kind;
  final RecordPhase phase;

  /// 当前这一段已经识别到的单号。识别前为空。
  final String? trackingNo;
  final RecorderState recorder;

  /// 本次打开录制页后保存的录像，最新在前。
  final List<Recording> saved;
  final RecordNotice? notice;

  bool get isRecording => recorder.isRecording;

  /// 已经开录但还在等面单，界面要明确告诉用户“把面单对准镜头”。
  bool get isAwaitingCode =>
      isRecording && (trackingNo == null || trackingNo!.isEmpty);

  RecordSessionState copyWith({
    RecordingKind? kind,
    RecordPhase? phase,
    String? trackingNo,
    bool clearTrackingNo = false,
    RecorderState? recorder,
    List<Recording>? saved,
    RecordNotice? notice,
  }) => RecordSessionState(
    kind: kind ?? this.kind,
    phase: phase ?? this.phase,
    trackingNo: clearTrackingNo ? null : (trackingNo ?? this.trackingNo),
    recorder: recorder ?? this.recorder,
    saved: saved ?? this.saved,
    notice: notice ?? this.notice,
  );
}

/// 全自动录制流程：
/// 1. 进页面 → 相机就绪 → 立刻开录（水印只有时间和打包员）；
/// 2. 识别到面单 → 把单号写进水印，同一段录像继续录；
/// 3. 识别到另一张面单 → 结束当前段、保存，随即用新单号开下一段；
/// 4. 手动结束 / 长时间无操作 → 结束并保存。
/// 所有动作串行执行，连续快速扫码、超时与手动结束同时发生也不会出现两段同时录制。
class RecordController extends Notifier<RecordSessionState> {
  late Recorder _recorder;
  Future<void> _queue = Future.value();
  var _noticeId = 0;

  /// 无操作自动结束计时器：开始录制和每次扫码时重置，结束时取消。
  Timer? _idleTimer;

  @override
  RecordSessionState build() {
    _recorder = ref.watch(recorderProvider);
    final scans = _recorder.scans.listen(
      (e) => _enqueue(() => _handleScan(e.raw)),
    );
    final states = _recorder.states.listen(
      (s) => state = state.copyWith(recorder: s),
    );
    ref.onDispose(() {
      _idleTimer?.cancel();
      unawaited(scans.cancel());
      unawaited(states.cancel());
    });
    unawaited(_autoStart());
    return RecordSessionState(
      kind: RecordingKind.shipment,
      recorder: _recorder.current,
    );
  }

  /// 录制中不允许切换模式，避免一段录像的水印和类型不一致。
  void setKind(RecordingKind kind) {
    if (!state.isRecording) state = state.copyWith(kind: kind);
  }

  /// 手动补单号：扫不到面单时的兜底，行为与识别到面单一致。
  void submitManual(String raw) => _enqueue(() => _handleScan(raw));

  /// 手动结束后想再录一段：不带单号重开，等识别到面单再补上。
  void restart() => _enqueue(() => _start(trackingNo: null));

  void stop() => _enqueue(_finishCurrent);

  /// 进页面自动开录。相机没就绪时先启动预览，再开第一段。
  Future<void> _autoStart() async {
    final preview = await _recorder.startPreview();
    final failure = preview.when(ok: (_) => null, err: (f) => f);
    if (failure != null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, failure.message ?? '');
      return;
    }
    await _start(trackingNo: null);
  }

  void _enqueue(Future<void> Function() task) {
    _queue = _queue.then((_) async {
      try {
        await task();
      } on Object catch (e) {
        _notify(RecordNoticeType.failed, '$e');
      }
    });
  }

  Future<void> _handleScan(String raw) async {
    final no = normalizeTrackingNo(raw);
    if (no == ScanCodes.stop) {
      await _finishCurrent();
      return;
    }
    if (!isPlausibleTrackingNo(no)) {
      _notify(RecordNoticeType.invalidCode, raw.trim());
      return;
    }
    final current = state.trackingNo;
    // 面单一直在镜头里会被反复识别，同一单号不算切单，但算作有操作。
    if (current == no && _recorder.current.isRecording) {
      _armIdleTimer();
      return;
    }
    if (!_recorder.current.isRecording) {
      await _start(trackingNo: no);
      return;
    }
    // 已经开录但还没有单号：不切段，直接把单号补进当前这一段的水印。
    if (current == null || current.isEmpty) {
      state = state.copyWith(trackingNo: no, phase: RecordPhase.capturing);
      await _recorder.updateWatermark(_watermarkLines(no));
      _armIdleTimer();
      _notify(RecordNoticeType.bound, no);
      return;
    }
    // 换了一张面单：结束当前段，用新单号开下一段。
    await _finishCurrent();
    await _start(trackingNo: no);
  }

  Future<void> _start({required String? trackingNo}) async {
    final kind = state.kind;
    final lines = trackingNo == null
        ? _baseWatermarkLines()
        : _watermarkLines(trackingNo);
    final result = await _recorder.startRecording(
      RecordingRequest(
        trackingNo: trackingNo ?? '',
        kind: kind,
        quality: ref.read(recordingSettingsProvider).quality,
        watermarkLines: lines,
      ),
    );
    if (result.isOk) {
      state = state.copyWith(
        trackingNo: trackingNo,
        clearTrackingNo: trackingNo == null,
        phase: trackingNo == null
            ? RecordPhase.awaitingCode
            : RecordPhase.capturing,
      );
      _armIdleTimer();
    } else {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, trackingNo ?? '');
    }
  }

  /// 还没识别到单号时的水印：只有打包员一行，时间由平台层逐帧写。
  List<String> _baseWatermarkLines() => [ref.read(operatorNameProvider)];

  List<String> _watermarkLines(String no) => buildWatermarkLines(
    trackingNo: no,
    kindLabel: state.kind.label(AppStrings.zh),
    operatorName: ref.read(operatorNameProvider),
  );

  void _armIdleTimer() {
    _idleTimer?.cancel();
    final minutes = ref.read(recordingSettingsProvider).idleTimeoutMinutes;
    _idleTimer = Timer(
      Duration(minutes: minutes),
      () => _enqueue(
        () => _finishCurrent(savedNotice: RecordNoticeType.autoStopped),
      ),
    );
  }

  /// 结束并保存当前录像。savedNotice 决定成功后的提示类型（手动结束或超时）。
  Future<void> _finishCurrent({
    RecordNoticeType savedNotice = RecordNoticeType.saved,
  }) async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final current = _recorder.current;
    if (!current.isRecording) {
      state = state.copyWith(phase: RecordPhase.stopped, clearTrackingNo: true);
      return;
    }
    // 单号可能在录制中途才识别到，以控制器为准，平台层的不作为依据。
    final no = state.trackingNo ?? current.trackingNo;
    final output = (await _recorder.stopRecording()).valueOrNull;
    state = state.copyWith(clearTrackingNo: true);
    if (output == null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, no ?? '');
      return;
    }
    // 没识别到单号的段也保存，只是单号留空，事后可以补绑。
    final recording = output.toRecording(
      meta: SyncMeta.create(
        deviceId: ref.read(deviceIdProvider).value ?? 'local-device',
        clock: ref.read(clockProvider),
      ),
      trackingNo: no ?? '',
      kind: current.kind ?? state.kind,
      // 打包员实体接入前暂用名字作为 id。
      operatorId: ref.read(operatorNameProvider),
    );
    final saved = (await ref.read(recordingRepositoryProvider).save(recording))
        .valueOrNull;
    if (saved == null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, no ?? '');
      return;
    }
    state = state.copyWith(
      saved: [saved, ...state.saved],
      phase: RecordPhase.stopped,
    );
    _notify(savedNotice, no ?? '');
  }

  void _notify(RecordNoticeType type, String subject) =>
      state = state.copyWith(notice: RecordNotice(++_noticeId, type, subject));
}

final recordControllerProvider =
    NotifierProvider<RecordController, RecordSessionState>(
      RecordController.new,
    );
