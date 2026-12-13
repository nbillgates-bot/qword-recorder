import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../l10n/strings_ext.dart';
import '../application/record_controller.dart';
import 'widgets/record_controls.dart';
import 'widgets/record_preview.dart';

/// 录制页：这一页只做一件事——把镜头画面铺满，让用户看着屏幕确认在录。
/// 顶部是状态条和结束按钮，底部只有单号输入。其余一切（模式切换、本次录制列表）
/// 都已移除：模式在首页进入时就已经定了，录完的片段去证据库看。
class RecordPage extends ConsumerStatefulWidget {
  const RecordPage({super.key, this.initialKind});

  /// 从首页“开始发货打包录像 / 开始退货拆包录像”进入时带入的模式。
  final RecordingKind? initialKind;

  @override
  ConsumerState<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends ConsumerState<RecordPage> {
  OverlayEntry? _noticeOverlay;
  Timer? _noticeTimer;
  @override
  void initState() {
    super.initState();
    _applyInitialKind();
    // 标记页面已打开：防打扰据此保持亮屏，即使还没识别到单号、还没开录。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(recordControllerProvider.notifier).setOnRecordPage(true);
      }
    });
  }

  @override
  void dispose() {
    // 离开录制页，放开亮屏锁。
    _noticeTimer?.cancel();
    _noticeOverlay?.remove();
    ref.read(recordControllerProvider.notifier).setOnRecordPage(false);
    super.dispose();
  }

  @override
  void didUpdateWidget(RecordPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialKind != widget.initialKind) _applyInitialKind();
  }

  /// 不能在 build 期间修改 Provider，推迟到当前帧之后。
  void _applyInitialKind() {
    final kind = widget.initialKind;
    if (kind == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(recordControllerProvider.notifier).setKind(kind);
    });
  }

  /// 顶部浮动提示。
  /// 不用 SnackBar：它固定在底部，正好压住焦段按钮和结束按钮。
  /// 这里用 OverlayEntry 放在导航栏下方，几秒后自动消失。
  void _showNotice(AppStrings s, RecordNotice notice) {
    _noticeOverlay?.remove();
    final entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: MediaQuery.paddingOf(ctx).top + kToolbarHeight + AppSpacing.sm,
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ctx.colors.textPrimary,
                borderRadius: AppRadius.mdAll,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Text(
                  _noticeText(s, notice),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.label.copyWith(color: ctx.colors.surface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(entry);
    _noticeOverlay = entry;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 2), () {
      entry.remove();
      if (_noticeOverlay == entry) _noticeOverlay = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    ref.listen(recordControllerProvider.select((st) => st.notice), (
      prev,
      next,
    ) {
      if (next == null || next.id == prev?.id) return;
      _showNotice(s, next);
    });
    return Scaffold(
      backgroundColor: context.colors.preview,
      appBar: AppBar(
        backgroundColor: context.colors.preview,
        foregroundColor: context.colors.onPreview,
        title: Text(
          s.navRecord,
          style: AppTextStyles.title.copyWith(color: context.colors.onPreview),
        ),
      ),
      body: context.windowSize.isCompact
          ? const _CompactRecordLayout()
          : const _WideRecordLayout(),
    );
  }
}

/// 手机：镜头占满宽度和大部分高度，底部一行操作。
class _CompactRecordLayout extends StatelessWidget {
  const _CompactRecordLayout();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const Expanded(child: RecordPreview(aspectRatio: 9 / 16, fill: true)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: RecordControls(),
            ),
          ),
        ],
      );
}

/// 平板 / 电脑：左边大画面，右边操作，画面仍占主要宽度。
class _WideRecordLayout extends StatelessWidget {
  const _WideRecordLayout();

  @override
  Widget build(BuildContext context) => RecPageBody(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(flex: 3, child: RecordPreview(aspectRatio: 16 / 9)),
              const SizedBox(width: AppSpacing.xl),
              Expanded(
                flex: 1,
                child: SingleChildScrollView(child: RecordControls()),
              ),
            ],
          ),
        ),
      );
}

String _noticeText(AppStrings s, RecordNotice n) => switch (n.type) {
  RecordNoticeType.saved => s.recordSaved(n.subject),
  RecordNoticeType.autoStopped => s.recordAutoStopped(n.subject),
  RecordNoticeType.invalidCode => s.recordInvalidCode(n.subject),
  RecordNoticeType.duplicate => s.recordDuplicate(n.subject),
  RecordNoticeType.failed => s.recordFailed(n.subject),
};
