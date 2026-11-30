import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/typography.dart';

enum RecButtonVariant { primary, secondary, text, danger }

enum RecButtonSize { medium, large }

/// 全 App 唯一的按钮组件。需要新样式时加 variant，不要另写按钮。
class RecButton extends StatelessWidget {
  const RecButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = RecButtonVariant.primary,
    this.size = RecButtonSize.medium,
    this.isLoading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final RecButtonVariant variant;
  final RecButtonSize size;
  final bool isLoading;

  /// 撑满父容器宽度。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, side) = switch (variant) {
      RecButtonVariant.primary => (c.brand, c.onBrand, BorderSide.none),
      RecButtonVariant.secondary => (
          c.surface,
          c.textPrimary,
          BorderSide(color: c.border),
        ),
      RecButtonVariant.text => (Colors.transparent, c.brand, BorderSide.none),
      RecButtonVariant.danger => (c.danger, c.onBrand, BorderSide.none),
    };
    final height = size == RecButtonSize.large ? 52.0 : 44.0;

    final button = TextButton(
      onPressed: isLoading ? null : onPressed,
      style: TextButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg.withValues(alpha: bg.a * 0.5),
        disabledForegroundColor: fg.withValues(alpha: 0.6),
        minimumSize: Size(0, height),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        textStyle: AppTextStyles.label,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: side,
        ),
      ),
      child: isLoading
          ? SizedBox.square(
              dimension: AppIconSizes.md,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: AppIconSizes.md),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
