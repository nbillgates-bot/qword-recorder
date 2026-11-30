import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';
import '../tokens/typography.dart';

/// 状态标签：发货/退货、纠纷中、已备份等。
class RecTag extends StatelessWidget {
  const RecTag({
    super.key,
    required this.label,
    this.tone = RecTone.neutral,
    this.icon,
  });

  final String label;
  final RecTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = tone.foreground(c);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background(c),
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppIconSizes.sm - 2, color: fg),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
