import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';
import '../tokens/typography.dart';
import 'rec_card.dart';

/// 统计数字块：今日发货、今日退货、纠纷中等。
class RecStatTile extends StatelessWidget {
  const RecStatTile({
    super.key,
    required this.label,
    required this.value,
    this.hint,
    this.icon,
    this.tone = RecTone.neutral,
    this.onTap,
  });

  final String label;
  final String value;
  final String? hint;
  final IconData? icon;
  final RecTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RecCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: AppIconSizes.sm, color: tone.foreground(c)),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: AppTextStyles.metric.copyWith(color: c.textPrimary),
          ),
          if (hint != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              hint!,
              style: AppTextStyles.caption.copyWith(color: c.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}
