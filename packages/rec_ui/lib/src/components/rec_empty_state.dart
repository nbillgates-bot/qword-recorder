import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';
import '../tokens/typography.dart';
import 'rec_icon_badge.dart';

/// 空状态 / 提示状态。错误视图也基于它，见 RecErrorView。
class RecEmptyState extends StatelessWidget {
  const RecEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.tone = RecTone.neutral,
  });

  final IconData icon;
  final String title;
  final String? message;

  /// 通常是一个 RecButton。
  final Widget? action;
  final RecTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RecIconBadge(
              icon: icon,
              tone: tone,
              size: AppIconSizes.xl,
              isCircle: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.subtitle.copyWith(color: c.textPrimary),
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: c.textSecondary),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpacing.xl),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 错误视图：复用 RecEmptyState，只固定图标和语气色。
class RecErrorView extends StatelessWidget {
  const RecErrorView({
    super.key,
    required this.title,
    this.message,
    this.action,
  });

  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => RecEmptyState(
        icon: Icons.error_outline_rounded,
        tone: RecTone.danger,
        title: title,
        message: message,
        action: action,
      );
}
