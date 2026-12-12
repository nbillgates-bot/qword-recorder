import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../app/routes.dart';
import '../l10n/strings_ext.dart';
import 'recording_kind_ui.dart';

/// 一条录像的列表行。首页“最近录像”、证据库、录制页共用。
/// 默认点开播放页；需要别的行为时传 onTap 覆盖。
class RecordingTile extends StatelessWidget {
  const RecordingTile({super.key, required this.recording, this.onTap});

  final Recording recording;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final kind = recording.kind;
    final meta = [
      formatShortDateTime(recording.startedAt),
      formatDuration(recording.duration),
      formatBytes(recording.sizeBytes),
    ].join(' · ');
    return RecListTile(
      isMonoTitle: true,
      title: recording.trackingNo.isEmpty ? s.videoUntitled : recording.trackingNo,
      leading: RecIconBadge(icon: kind.icon, tone: kind.tone),
      subtitle: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RecTag(label: kind.label(s), tone: kind.tone),
          if (recording.isDisputed)
            RecTag(label: s.tagDisputed, tone: RecTone.danger),
          Text(meta),
        ],
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.colors.textMuted,
      ),
      onTap: onTap ?? () => context.push(AppRoutes.recordingDetail, extra: recording),
    );
  }
}
