import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../../app/providers.dart';
import '../../../../l10n/strings_ext.dart';
import '../../../../shared/debug_overlay.dart';
import '../../../../shared/recording_kind_ui.dart';
import '../../../../shared/recording_tile.dart';
import '../../application/record_controller.dart';

/// 模式切换、当前状态、结束 / 手动输入 / 模拟扫码。
/// 录制是进页面自动开始的，所以这里不再有“开始”按钮，只有结束。
class RecordControls extends ConsumerWidget {
  const RecordControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.colors;
    final st = ref.watch(recordControllerProvider);
    final ctrl = ref.read(recordControllerProvider.notifier);
    final demoScan = ref.watch(demoScanProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RecSegmented<RecordingKind>(
          segments: [
            for (final k in RecordingKind.values)
              RecSegment(
                value: k,
                label: k.label(s),
                icon: k.icon,
                tone: k.tone,
              ),
          ],
          value: st.isRecording ? (st.recorder.kind ?? st.kind) : st.kind,
          onChanged: st.isRecording ? null : ctrl.setKind,
        ),
        const SizedBox(height: AppSpacing.md),
        _StatusBlock(state: st),
        const SizedBox(height: AppSpacing.lg),
        if (st.isRecording)
          RecButton(
            label: s.recordStop,
            icon: Icons.stop_rounded,
            variant: RecButtonVariant.danger,
            size: RecButtonSize.large,
            expand: true,
            onPressed: ctrl.stop,
          )
        else if (st.phase == RecordPhase.stopped)
          RecButton(
            label: s.recordRestart,
            icon: Icons.fiber_manual_record_rounded,
            size: RecButtonSize.large,
            expand: true,
            onPressed: ctrl.restart,
          ),
        if (st.isRecording) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            '${s.recordAutoSplitHint}。${s.recordModeLocked}',
            style: AppTextStyles.caption.copyWith(color: c.textSecondary),
          ),
        ],
        if (ref.watch(debugOverlayProvider))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: RecButton(
              label: s.recordInjectLabel,
              icon: Icons.science_outlined,
              variant: RecButtonVariant.secondary,
              expand: true,
              onPressed: () => _injectTestLabel(context),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: RecButton(
                label: s.recordManualInput,
                icon: Icons.keyboard_outlined,
                variant: RecButtonVariant.secondary,
                expand: true,
                onPressed: () => _manualInput(context, ctrl),
              ),
            ),
            if (demoScan != null) ...[
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: RecButton(
                  label: s.recordSimulateScan,
                  icon: Icons.qr_code_scanner_rounded,
                  variant: RecButtonVariant.secondary,
                  expand: true,
                  onPressed: demoScan,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// 调试用：把内置测试面单当作一帧相机画面送进识别链路，
  /// 验证“识别 → 自动开录 → 切单”在真机上是否正常。
  Future<void> _injectTestLabel(BuildContext context) async {
    const controller = MethodChannel('recorder/methods');
    final path = await _testLabelPath();
    try {
      await controller.invokeMethod<void>('injectFrame', {'path': path});
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// 测试面单路径：iOS 在 App 沙盒 Documents，Android 在 /data/local/tmp。
  /// 正式版本不会走到这里，只用于调试模式。
  Future<String> _testLabelPath() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      const channel = MethodChannel('recorder/preview');
      final docs = await channel.invokeMethod<String>('getDocumentsPath');
      return '${docs ?? ''}/label1.png';
    }
    return '/data/local/tmp/label1.png';
  }

  Future<void> _manualInput(BuildContext context, RecordController ctrl) async {
    final s = context.s;
    final raw = await showRecTextInputDialog(
      context,
      title: s.recordManualInput,
      hint: s.searchHint,
      confirmLabel: s.confirm,
      cancelLabel: s.cancel,
    );
    if (raw != null && raw.trim().isNotEmpty) ctrl.submitManual(raw);
  }
}

/// 当前这一段在做什么：等相机、录制中待识别、录制中已识别、已结束。
/// 用户不开录也点不出效果，所以状态必须一眼读懂。
class _StatusBlock extends StatelessWidget {
  const _StatusBlock({required this.state});

  final RecordSessionState state;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final (icon, color, text) = switch (state.phase) {
      RecordPhase.starting => (
        Icons.hourglass_top_rounded,
        c.textSecondary,
        s.recordCameraStarting,
      ),
      RecordPhase.awaitingCode => (
        Icons.center_focus_strong_rounded,
        c.warning,
        s.recordAwaitingCode,
      ),
      RecordPhase.capturing => (
        Icons.fiber_manual_record_rounded,
        c.recording,
        state.trackingNo == null || state.trackingNo!.isEmpty
            ? s.recordRecording
            : '${s.recordRecording}  ${state.trackingNo}',
      ),
      RecordPhase.stopped => (
        Icons.check_circle_outline_rounded,
        c.success,
        s.recordReady,
      ),
      RecordPhase.failed => (
        Icons.error_outline_rounded,
        c.danger,
        s.recordFailed(''),
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(icon, size: AppIconSizes.md, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                text,
                style: AppTextStyles.label.copyWith(color: c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 本次打开录制页后保存的录像。
class RecordSessionList extends ConsumerWidget {
  const RecordSessionList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final saved = ref.watch(recordControllerProvider.select((st) => st.saved));
    return RecGroupedList(
      title: s.recordSessionList,
      children: saved.isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  s.recordSessionEmpty,
                  style: AppTextStyles.caption.copyWith(
                    color: context.colors.textMuted,
                  ),
                ),
              ),
            ]
          : [for (final r in saved) RecordingTile(recording: r)],
    );
  }
}
