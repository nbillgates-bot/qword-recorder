import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../../app/providers.dart';
import '../../../../l10n/strings_ext.dart';
import '../../application/record_controller.dart';

/// 录制页的操作区。刻意保持极简：状态 + 结束 + 单号输入。
///
/// 模式（发货/退货）在首页点进这一页时就定了，这里不再给切换入口；
/// 本次录了什么去证据库看，不在录制页堆列表——录制时用户只需要确认“在录”。
class RecordControls extends ConsumerStatefulWidget {
  const RecordControls({super.key});

  @override
  ConsumerState<RecordControls> createState() => _RecordControlsState();
}

class _RecordControlsState extends ConsumerState<RecordControls> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  /// 手电筒状态只影响这一个按钮的图标，放页面局部即可。
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    final on = await ref.read(recorderProvider).toggleTorch();
    if (mounted) setState(() => _torchOn = on);
  }

  /// 单号输入完（回车或点确认）立即开录。这是没有面单或识别失败时的唯一兜底，
  /// 所以必须一步到位：输入 → 开录，中间不再点别的按钮。
  void _submit() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;
    _controller.clear();
    _focusNode.unfocus();
    ref.read(recordControllerProvider.notifier).submitManual(raw);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final st = ref.watch(recordControllerProvider);
    final ctrl = ref.read(recordControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: _StatusRow(state: st)),
            _TorchButton(isOn: _torchOn, onToggle: _toggleTorch),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (st.isRecording)
          RecButton(
            label: s.recordStop,
            icon: Icons.stop_rounded,
            variant: RecButtonVariant.danger,
            size: RecButtonSize.large,
            expand: true,
            onPressed: ctrl.stop,
          ),
        const SizedBox(height: AppSpacing.md),
        // 单号输入：既能键盘输入，也能用扫码枪（HID 键盘会把内容敲进这个框，
        // 回车即触发开录）。镜头自动识别到面单的情况不经过这里。
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                style: AppTextStyles.mono.copyWith(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: s.recordManualInputHint,
                  prefixIcon: Icon(
                    Icons.keyboard_outlined,
                    size: AppIconSizes.md,
                    color: c.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            RecButton(label: s.confirm, onPressed: _submit),
          ],
        ),
      ],
    );
  }
}

/// 手电筒开关。暗光下没有它，面单上的条码基本识别不出来。
class _TorchButton extends StatelessWidget {
  const _TorchButton({required this.isOn, required this.onToggle});

  final bool isOn;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: context.s.recordTorch,
      child: IconButton(
        onPressed: onToggle,
        icon: Icon(
          isOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
          color: isOn ? c.brand : c.textSecondary,
        ),
      ),
    );
  }
}

/// 一行状态：等面单 / 录制中（带单号） / 正在启动 / 失败。
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.state});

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
      RecordPhase.waitingForCode => (
        Icons.center_focus_strong_rounded,
        c.warning,
        s.recordReady,
      ),
      RecordPhase.stopped => (
        Icons.check_circle_outline_rounded,
        c.success,
        s.recordReady,
      ),
      RecordPhase.capturing => (
        Icons.fiber_manual_record_rounded,
        c.recording,
        state.trackingNo == null || state.trackingNo!.isEmpty
            ? s.recordRecording
            : '${s.recordRecording}  ${state.trackingNo}',
      ),
      RecordPhase.failed => (
        Icons.error_outline_rounded,
        c.danger,
        s.recordFailed(''),
      ),
    };
    return Row(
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
    );
  }
}
