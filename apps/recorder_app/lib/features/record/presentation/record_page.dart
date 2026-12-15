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

  /// 从首页“开始发货录像 / 开始收货录像”进入时带入的模式。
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
        bottom: const _RecordHintBar(),
      ),
      body: context.windowSize.isCompact
          ? const _CompactRecordLayout()
          : const _WideRecordLayout(),
    );
  }
}

/// 工具栏下方的一行小字：连续录像已开启、扫到新面单自动开新录像。
///
/// 放在工具栏而不是叠在画面上：画面里任何文字都会挡住面单，深色画面上
/// 11 号小字也确实看不清；工具栏是常亮的，用户抬头就能看到。
class _RecordHintBar extends StatelessWidget implements PreferredSizeWidget {
  const _RecordHintBar();

  /// 两行 11 号字刚好放下，不额外留白——它紧贴在标题下面，不是独立的一块。
  @override
  Size get preferredSize => const Size.fromHeight(32);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg + AppSpacing.sm,
        0,
        AppSpacing.lg,
        0,
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: Text(
          context.s.recordPreviewHint,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(
            fontSize: 11,
            height: 1.35,
            color: c.onPreview.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}

/// 手机：镜头占满宽度和大部分高度，底部一行操作。
class _CompactRecordLayout extends StatelessWidget {
  const _CompactRecordLayout();

  @override
  Widget build(BuildContext context) => const Column(
        children: [
          Expanded(child: RecordPreview(aspectRatio: 9 / 16, fill: true)),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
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
  Widget build(BuildContext context) => const RecPageBody(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: RecordPreview(aspectRatio: 16 / 9)),
              SizedBox(width: AppSpacing.xl),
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
