import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';
import '../tokens/typography.dart';

class RecSegment<T> {
  const RecSegment({
    required this.value,
    required this.label,
    this.icon,
    this.tone = RecTone.brand,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// 选中时的文字颜色，发货/退货各用自己的识别色。
  final RecTone tone;
}

/// 分段切换：发货/退货模式、筛选类型等。
class RecSegmented<T> extends StatelessWidget {
  const RecSegmented({
    super.key,
    required this.segments,
    required this.value,
    this.onChanged,
  });

  final List<RecSegment<T>> segments;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surfaceMuted,
          borderRadius: AppRadius.mdAll,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Row(
            children: [
              for (final s in segments)
                Expanded(
                  child: _SegmentButton<T>(
                    segment: s,
                    isSelected: s.value == value,
                    onTap: onChanged == null ? null : () => onChanged!(s.value),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _SegmentButton<T> extends StatelessWidget {
  const _SegmentButton({
    required this.segment,
    required this.isSelected,
    this.onTap,
  });

  final RecSegment<T> segment;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = isSelected ? segment.tone.foreground(c) : c.textSecondary;
    return Semantics(
      button: true,
      selected: isSelected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: isSelected ? c.surface : Colors.transparent,
            borderRadius: AppRadius.smAll,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (segment.icon != null) ...[
                Icon(segment.icon, size: AppIconSizes.sm, color: fg),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  segment.label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
