import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../../app/providers.dart';
import '../../../../l10n/strings_ext.dart';
import '../../application/record_controller.dart';

/// 录制页的操作区。刻意保持极简：状态 + 结束 + 两个图标按钮。
///
/// 手电筒和手动输入都收成图标按钮，不占常驻空间——录制时画面越大越好。
/// 模式（发货/退货）在首页点进这一页时就定了，这里不再给切换入口。
class RecordControls extends ConsumerStatefulWidget {
  const RecordControls({super.key});

  @override
  ConsumerState<RecordControls> createState() => _RecordControlsState();
}

class _RecordControlsState extends ConsumerState<RecordControls> {
  /// 手电筒状态只影响这一个按钮的图标，放页面局部即可。
  bool _torchOn = false;

  /// 这台机器支持的焦段，进来时问一次平台层。
  ///
  /// 平台层目前固定只返回广角（超广角/长焦对识别面单有害，理由见原生侧注释），
  /// 所以这个列表长度是 1，下面的焦段按钮行不会显示。
  /// 保留这套代码是为了以后换机型或调整策略时能直接启用。
  List<String> _lenses = const [];

  /// 当前选中的焦段。
  String _lens = 'wide';

  @override
  void initState() {
    super.initState();
    _loadLenses();
  }

  Future<void> _loadLenses() async {
    final list = await ref.read(recorderProvider).availableLenses();
    if (!mounted) return;
    // 原生侧启动时用的就是物理广角（和「广角」按钮同一颗设备），
    // 所以这里选中广角只是把 UI 状态对齐，不需要再调一次 setLens。
    setState(() {
      _lenses = list;
      _lens = list.contains('wide') ? 'wide' : (list.firstOrNull ?? 'wide');
    });
  }

  Future<void> _selectLens(String lens) async {
    final ok = await ref.read(recorderProvider).setLens(lens);
    if (!mounted || !ok) return;
    setState(() => _lens = lens);
  }

  Future<void> _toggleTorch() async {
    final on = await ref.read(recorderProvider).toggleTorch();
    if (mounted) setState(() => _torchOn = on);
  }

  /// 弹出单号输入。用底部弹窗而不是常驻输入框：
  /// 录制时这个框基本用不上，一直显示反而挤占画面。
  /// 弹窗里既能键盘输入，也能用扫码枪（HID 键盘会把内容敲进去，回车即提交）。
  Future<void> _openManualInput() async {
    final raw = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => const _ManualInputSheet(),
    );
    if (raw == null || raw.trim().isEmpty) return;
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
            _IconAction(
              icon: _torchOn
                  ? Icons.flashlight_on_rounded
                  : Icons.flashlight_off_rounded,
              tooltip: s.recordTorch,
              isActive: _torchOn,
              onTap: _toggleTorch,
            ),
            _IconAction(
              icon: Icons.keyboard_outlined,
              tooltip: s.recordManualInput,
              onTap: _openManualInput,
            ),
          ],
        ),
        // 焦段预设：只显示这台机器真的有的镜头。
        if (_lenses.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              for (final lens in _lenses) ...[
                Expanded(
                  child: _LensButton(
                    label: switch (lens) {
                      'ultraWide' => s.lensUltraWide,
                      'telephoto' => s.lensTelephoto,
                      _ => s.lensWide,
                    },
                    isActive: lens == _lens,
                    onTap: () => _selectLens(lens),
                  ),
                ),
                if (lens != _lenses.last) const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ],
        if (st.isRecording) ...[
          const SizedBox(height: AppSpacing.md),
          RecButton(
            label: s.recordStop,
            icon: Icons.stop_rounded,
            variant: RecButtonVariant.danger,
            size: RecButtonSize.large,
            expand: true,
            onPressed: ctrl.stop,
          ),
        ],
        // 录制中显示防打扰说明，让用户知道锁屏、来电都有处理。
        if (st.isRecording) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            s.recordKeepAwakeHint,
            style: AppTextStyles.caption.copyWith(color: c.textMuted),
          ),
        ],
      ],
    );
  }
}

/// 单号输入弹窗。打开即聚焦，输入完回车直接开录。
class _ManualInputSheet extends StatefulWidget {
  const _ManualInputSheet();

  @override
  State<_ManualInputSheet> createState() => _ManualInputSheetState();
}

class _ManualInputSheetState extends State<_ManualInputSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _confirm() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;
    Navigator.of(context).pop(raw);
  }

  /// 用摄像头扫码。
  ///
  /// 不再单开一个扫码页：录制页本身就是一个实时扫码器，再开一个会跟主相机
  /// 抢同一个 AVCaptureSession，两边都拿不到画面。
  /// 这里只负责收起面板让出画面，用户对准面单即可自动识别开录。
  void _scanWithDevice(BuildContext context) {
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.s.recordAimAtLabel)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    return Padding(
      // 键盘弹起时把内容顶上去，输入框不被挡住。
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.recordManualInput,
                style: AppTextStyles.subtitle.copyWith(color: c.textPrimary),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                s.recordManualInputHint,
                style: AppTextStyles.caption.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              // 扫码按钮贴在输入框右侧：扫码枪和手动输入是同一个入口的两种填法，
              // 放一起用户一眼就知道这里既能打也能扫。
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _confirm(),
                      style: AppTextStyles.mono.copyWith(color: c.textPrimary),
                      decoration: InputDecoration(
                        hintText: s.recordManualInputHint,
                        suffixIcon: IconButton(
                          tooltip: s.scanTooltip,
                          onPressed: () => _scanWithDevice(context),
                          icon: Icon(
                            Icons.qr_code_scanner_rounded,
                            color: c.brand,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              RecButton(
                label: s.recordStartNow,
                icon: Icons.fiber_manual_record_rounded,
                size: RecButtonSize.large,
                expand: true,
                onPressed: _confirm,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 焦段预设按钮。用户自己选镜头，这是唯一会改变录制画面的地方。
class _LensButton extends StatelessWidget {
  const _LensButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: isActive ? c.brand : c.surfaceMuted,
          borderRadius: AppRadius.mdAll,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTextStyles.label.copyWith(
            color: isActive ? c.onBrand : c.textSecondary,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// 状态行右侧的小图标按钮，统一外观。
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: isActive ? c.brand : c.textSecondary),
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
        // 用「相机」图标而不是「对焦框」：对焦框（方框四角）看起来很像全屏按钮，
        // 用户会去点它。这里只是状态提示，不响应点击。
        Icons.videocam_outlined,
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
