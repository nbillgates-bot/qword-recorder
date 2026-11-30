import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/typography.dart';

/// 分组标题，右侧可带一个文字操作（如“查看全部”）。
class RecSectionHeader extends StatelessWidget {
  const RecSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppTextStyles.subtitle.copyWith(color: c.textPrimary),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: c.brand,
                textStyle: AppTextStyles.label,
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}
