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

/// 模式切换、提示、结束 / 手动输入 / 模拟扫码按钮。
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
              RecSegment(value: k, label: k.label(s), icon: k.icon, tone: k.tone),
          ],
          value: st.isRecording ? (st.recorder.kind ?? st.kind) : st.kind,
          onChanged: st.isRecording ? null : ctrl.setKind,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          st.isRecording
              ? '${s.recordAutoSplitHint}。${s.recordModeLocked}'
              : s.recordIdleHint,
          style: AppTextStyles.caption.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (st.isRecording) ...[
          RecButton(
            label: s.recordStop,
            icon: Icons.stop_rounded,
            variant: RecButtonVariant.danger,
            size: RecButtonSize.large,
            expand: true,
            onPressed: ctrl.stop,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (ref.watch(debugOverlayProvider))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: RecButton(
              label: s.recordInjectLabel,
              icon: Icons.science_outlined,
              variant: RecButtonVariant.secondary,
              expand: true,
              onPressed: () => _injectTestLabel(context),
            ),
          ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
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
    if (raw != null) ctrl.submitManual(raw);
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
