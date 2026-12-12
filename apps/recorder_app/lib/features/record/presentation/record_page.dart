import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../l10n/strings_ext.dart';
import '../application/record_controller.dart';
import 'widgets/record_controls.dart';
import 'widgets/record_preview.dart';

/// 录制页：手机上下排布，电脑左右排布，组件两端共用。
class RecordPage extends ConsumerStatefulWidget {
  const RecordPage({super.key, this.initialKind});

  /// 从首页“开始发货/退货录像”进入时带入的模式。
  final RecordingKind? initialKind;

  @override
  ConsumerState<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends ConsumerState<RecordPage> {
  @override
  void initState() {
    super.initState();
    _applyInitialKind();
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

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    ref.listen(recordControllerProvider.select((st) => st.notice), (
      prev,
      next,
    ) {
      if (next == null || next.id == prev?.id) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_noticeText(s, next))));
    });
    const gap = SizedBox(height: AppSpacing.xl);
    return Scaffold(
      appBar: AppBar(title: Text(s.navRecord)),
      body: context.windowSize.isCompact
          ? ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
              children: const [
                RecPageBody(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RecordPreview(),
                      gap,
                      RecordControls(),
                      gap,
                      RecordSessionList(),
                    ],
                  ),
                ),
              ],
            )
          : const RecPageBody(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: RecordPreview(aspectRatio: 16 / 9)),
                  SizedBox(width: AppSpacing.xl),
                  Expanded(
                    flex: 2,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: AppSpacing.xxl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [RecordControls(), gap, RecordSessionList()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

String _noticeText(AppStrings s, RecordNotice n) => switch (n.type) {
  RecordNoticeType.saved =>
    n.subject.isEmpty ? s.recordSavedNoCode : s.recordSaved(n.subject),
  RecordNoticeType.autoStopped => s.recordAutoStopped(n.subject),
  RecordNoticeType.bound => s.recordBound(n.subject),
  RecordNoticeType.invalidCode => s.recordInvalidCode(n.subject),
  RecordNoticeType.failed => s.recordFailed(n.subject),
};
