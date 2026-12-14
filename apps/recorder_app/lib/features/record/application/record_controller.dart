import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_recorder/rec_recorder.dart';

import '../../../app/providers.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_settings.dart';
import '../../../shared/speaker.dart';

/// 录制是自动的，但必须由面单触发：识别到单号才开始录，
/// 没有单号的画面不录——否则会存下一堆无主视频。
enum RecordPhase {
  /// 相机启动中，还没准备好。
  starting,

  /// 相机就绪，等面单。此时不录。
  waitingForCode,

  /// 正在录，单号已知。
  capturing,

  /// 已结束（手动或超时），等下一张面单。
  stopped,

  /// 相机或录制不可用。
  failed,
}

enum RecordNoticeType { saved, autoStopped, invalidCode, duplicate, failed }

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
    this.isOnRecordPage = false,
  });

  /// 下一段录像使用的模式。
  final RecordingKind kind;
  final RecordPhase phase;

  /// 当前这一段已经识别到的单号。
  final String? trackingNo;
  final RecorderState recorder;

  /// 本次打开录制页后保存的录像，最新在前。
  final List<Recording> saved;
  final RecordNotice? notice;

  /// 录制页当前是否在前台。防打扰靠它判断要不要保持亮屏：
  /// 停在录制页等面单时也不能息屏。
  final bool isOnRecordPage;

  bool get isRecording => recorder.isRecording;

  /// 相机好了但还没扫到面单，界面要引导用户把面单对准镜头。
  bool get isWaitingForCode =>
      phase == RecordPhase.waitingForCode ||
      phase == RecordPhase.starting ||
      phase == RecordPhase.stopped;

  RecordSessionState copyWith({
    RecordingKind? kind,
    RecordPhase? phase,
    String? trackingNo,
    bool clearTrackingNo = false,
    RecorderState? recorder,
    List<Recording>? saved,
    RecordNotice? notice,
    bool? isOnRecordPage,
  }) =>
      RecordSessionState(
        kind: kind ?? this.kind,
        phase: phase ?? this.phase,
        trackingNo: clearTrackingNo ? null : (trackingNo ?? this.trackingNo),
        recorder: recorder ?? this.recorder,
        saved: saved ?? this.saved,
        notice: notice ?? this.notice,
        isOnRecordPage: isOnRecordPage ?? this.isOnRecordPage,
      );
}

/// 全自动录制流程：
/// 1. 进页面启动相机，停在“等待面单”，不录；
/// 2. 识别到面单 → 用该单号开录，画面和元数据都归到这个单号下；
/// 3. 识别到另一张面单 → 结束并保存上一段，立即用新单号开下一段，
///    包裹与包裹之间以单号切分，互不混淆；
/// 4. 手动结束 / 长时间无操作 → 结束并保存，回到“等待面单”。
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
    unawaited(_prepareCamera());
    return RecordSessionState(
      kind: RecordingKind.shipment,
      recorder: _recorder.current,
    );
  }

  /// 录制中不允许切换模式，避免一段录像的水印和类型不一致。
  void setKind(RecordingKind kind) {
    if (!state.isRecording) state = state.copyWith(kind: kind);
  }

  /// 录制页进出时调用。防打扰据此决定是否保持亮屏。
  void setOnRecordPage(bool onPage) {
    if (state.isOnRecordPage == onPage) return;
    state = state.copyWith(isOnRecordPage: onPage);
  }

  /// 手动补单号：扫不到面单时的兜底，行为与识别到面单一致。
  void submitManual(String raw) => _enqueue(() => _handleScan(raw));

  void stop() => _enqueue(_finishCurrent);

  /// 来电 / 切后台时的静默结束：保存当前这一段，但不弹提示。
  /// 用户这时候看不到屏幕，弹提示没有意义，反而会在回来时堆一堆。
  void stopSilently() => _enqueue(() => _finishCurrent(silent: true));

  /// 启动相机。就绪后进入等待面单状态，不开录。
  Future<void> _prepareCamera() async {
    final preview = await _recorder.startPreview();
    final failure = preview.when(ok: (_) => null, err: (f) => f);
    if (failure != null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, failure.message ?? '');
      return;
    }
    state = state.copyWith(phase: RecordPhase.waitingForCode);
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
    // 换了一张面单：先结束并保存上一段，再开新的一段。
    await _finishCurrent(silent: true);

    // 同一个单号之前录过：照常录，但语音提示“重复录像”，
    // 界面上也标出来。一个单号本来就允许多段视频（补录、退货）。
    final isDuplicate = await _hasRecordedBefore(no);
    await _start(no, isDuplicate: isDuplicate);
  }

  /// 这个单号是否已经有录像。查询失败按“没录过”处理——
  /// 宁可少提示一次，也不要因为查库出错就阻止开录。
  Future<bool> _hasRecordedBefore(String trackingNo) async {
    final existing = await ref
        .read(recordingRepositoryProvider)
        .findByTrackingNo(trackingNo)
        .then((r) => r.valueOrNull);
    return existing != null && existing.isNotEmpty;
  }

  /// 单号已知才开录。没单号的画面不录，避免产生无主视频。
  Future<void> _start(String trackingNo, {bool isDuplicate = false}) async {
    final kind = state.kind;
    final result = await _recorder.startRecording(
      RecordingRequest(
        trackingNo: trackingNo,
        kind: kind,
        quality: ref.read(recordingSettingsProvider).quality,
        watermarkLines: _watermarkLines(trackingNo),
      ),
    );
    if (result.isOk) {
      state = state.copyWith(
        trackingNo: trackingNo,
        phase: RecordPhase.capturing,
      );
      _armIdleTimer();
      // 声音反馈：正常开录报尾号，重复单号明确提示，避免录了两遍还以为漏了。
      final speaker = ref.read(speakerProvider);
      if (isDuplicate) {
        unawaited(speaker.speak(AppStrings.zh.speakDuplicate));
        _notify(RecordNoticeType.duplicate, trackingNo);
      } else {
        unawaited(speaker.speak(AppStrings.zh.speakStart(trackingNo)));
      }
    } else {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, trackingNo);
    }
  }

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
  /// silent=true 时不发提示：切单时紧接着就开下一段，弹提示只会刷屏。
  Future<void> _finishCurrent({
    RecordNoticeType savedNotice = RecordNoticeType.saved,
    bool silent = false,
  }) async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final current = _recorder.current;
    if (!current.isRecording) {
      state = state.copyWith(
        phase: RecordPhase.waitingForCode,
        clearTrackingNo: true,
      );
      return;
    }
    final no = state.trackingNo ?? current.trackingNo;
    final output = (await _recorder.stopRecording()).valueOrNull;
    state = state.copyWith(
      phase: RecordPhase.waitingForCode,
      clearTrackingNo: true,
    );
    if (output == null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, no ?? '');
      return;
    }
    // 单号一定存在（没有单号不会开录）。为空说明平台层出了问题，不落库。
    if (no == null || no.isEmpty) return;
    final recording = output.toRecording(
      meta: SyncMeta.create(
        deviceId: ref.read(deviceIdProvider).value ?? 'local-device',
        clock: ref.read(clockProvider),
      ),
      trackingNo: no,
      kind: current.kind ?? state.kind,
      // 打包员实体接入前暂用名字作为 id。
      operatorId: ref.read(operatorNameProvider),
      // 存相对 Documents 的路径，否则 App 一更新容器 UUID 变了，老录像全部失效。
      documentsPath: ref.read(documentsPathProvider),
    );
    final saved = (await ref.read(recordingRepositoryProvider).save(recording))
        .valueOrNull;
    if (saved == null) {
      state = state.copyWith(phase: RecordPhase.failed);
      _notify(RecordNoticeType.failed, no);
      return;
    }
    state = state.copyWith(saved: [saved, ...state.saved]);
    if (!silent) _notify(savedNotice, no);
  }

  void _notify(RecordNoticeType type, String subject) => state =
      state.copyWith(notice: RecordNotice(++_noticeId, type, subject));
}

final recordControllerProvider =
    NotifierProvider<RecordController, RecordSessionState>(
      RecordController.new,
    );
