import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/typography.dart';

/// 列表行。标题默认用等宽数字样式，适合单号这类内容。
class RecListTile extends StatelessWidget {
  const RecListTile({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.isMonoTitle = false,
  });

  final String title;
  final Widget? leading;

  /// 副标题用 Widget，方便放一行标签。
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isMonoTitle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final titleStyle =
        (isMonoTitle ? AppTextStyles.mono : AppTextStyles.label)
            .copyWith(color: c.textPrimary);
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mdAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AppSpacing.md),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: titleStyle, overflow: TextOverflow.ellipsis),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    DefaultTextStyle.merge(
                      style: AppTextStyles.caption.copyWith(
                        color: c.textSecondary,
                      ),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.md),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
