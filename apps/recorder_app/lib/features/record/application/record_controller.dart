import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_recorder/rec_recorder.dart';

import '../../../app/providers.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_settings.dart';

enum RecordNoticeType { saved, autoStopped, invalidCode, failed }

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
    this.recorder = const RecorderState(),
    this.saved = const [],
    this.notice,
  });

  /// 下一段录像使用的模式。
  final RecordingKind kind;
  final RecorderState recorder;

  /// 本次打开录制页后保存的录像，最新在前。
  final List<Recording> saved;
  final RecordNotice? notice;

  bool get isRecording => recorder.isRecording;

  RecordSessionState copyWith({
    RecordingKind? kind,
    RecorderState? recorder,
    List<Recording>? saved,
    RecordNotice? notice,
  }) =>
      RecordSessionState(
        kind: kind ?? this.kind,
        recorder: recorder ?? this.recorder,
        saved: saved ?? this.saved,
        notice: notice ?? this.notice,
      );
}

/// 录制流程：扫码 → 开录；再扫下一单 → 保存当前并开录下一单；
/// 扫停止码或无操作超时 → 结束。所有动作串行执行，
/// 连续快速扫码、超时与手动结束同时发生，也不会出现两段同时录制。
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
    unawaited(_recorder.startPreview());
    return RecordSessionState(
      kind: RecordingKind.shipment,
      recorder: _recorder.current,
    );
  }

  /// 录制中不允许切换模式，避免一段录像的水印和类型不一致。
  void setKind(RecordingKind kind) {
    if (!state.isRecording) state = state.copyWith(kind: kind);
  }

  void submitManual(String raw) => _enqueue(() => _handleScan(raw));

  void stop() => _enqueue(_finishCurrent);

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
    final current = _recorder.current;
    // 面单一直在镜头里会被反复识别，同一单号不算切单，但算作有操作。
    if (current.isRecording && current.trackingNo == no) {
      _armIdleTimer();
      return;
    }
    await _finishCurrent();
    await _start(no);
  }

  Future<void> _start(String no) async {
    final kind = state.kind;
    final result = await _recorder.startRecording(
      RecordingRequest(
        trackingNo: no,
        kind: kind,
        quality: ref.read(recordingSettingsProvider).quality,
        watermarkLines: buildWatermarkLines(
          trackingNo: no,
          kindLabel: kind.label(AppStrings.zh),
          operatorName: ref.read(operatorNameProvider),
        ),
      ),
    );
    if (result.isOk) {
      _armIdleTimer();
    } else {
      _notify(RecordNoticeType.failed, no);
    }
  }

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
    final no = current.trackingNo;
    if (!current.isRecording || no == null) return;
    final output = (await _recorder.stopRecording()).valueOrNull;
    if (output == null) {
      _notify(RecordNoticeType.failed, no);
      return;
    }
    final recording = output.toRecording(
      meta: SyncMeta.create(
        deviceId: ref.read(deviceIdProvider).value ?? 'local-device',
        clock: ref.read(clockProvider),
      ),
      trackingNo: no,
      kind: current.kind ?? state.kind,
      // 打包员实体接入前暂用名字作为 id。
      operatorId: ref.read(operatorNameProvider),
    );
    final saved =
        (await ref.read(recordingRepositoryProvider).save(recording))
            .valueOrNull;
    if (saved == null) {
      _notify(RecordNoticeType.failed, no);
      return;
    }
    state = state.copyWith(saved: [saved, ...state.saved]);
    _notify(savedNotice, no);
  }

  void _notify(RecordNoticeType type, String subject) => state =
      state.copyWith(notice: RecordNotice(++_noticeId, type, subject));
}

final recordControllerProvider =
    NotifierProvider<RecordController, RecordSessionState>(
  RecordController.new,
);
