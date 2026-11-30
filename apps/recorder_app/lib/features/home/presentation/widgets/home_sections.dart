import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../../app/routes.dart';
import '../../../../l10n/strings_ext.dart';
import '../../../../shared/async_value_view.dart';
import '../../../../shared/recording_kind_ui.dart';
import '../../../../shared/recording_tile.dart';
import '../../application/home_providers.dart';

/// 主操作：两个大按钮，发货是品牌色主按钮。
class HomeStartButtons extends StatelessWidget {
  const HomeStartButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Row(
      children: [
        Expanded(
          child: RecButton(
            label: s.startShipment,
            icon: RecordingKind.shipment.icon,
            size: RecButtonSize.large,
            expand: true,
            onPressed: () =>
                context.go(AppRoutes.recordWith(RecordingKind.shipment)),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: RecButton(
            label: s.startReturn,
            icon: RecordingKind.returnInspection.icon,
            variant: RecButtonVariant.secondary,
            size: RecButtonSize.large,
            expand: true,
            onPressed: () =>
                context.go(AppRoutes.recordWith(RecordingKind.returnInspection)),
          ),
        ),
      ],
    );
  }
}

/// 一行摘要，替代原来四块统计卡：今日单量、纠纷数，点进去到证据库。
class HomeSummary extends ConsumerWidget {
  const HomeSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.colors;
    return AsyncValueView(
      value: ref.watch(dashboardStatsProvider),
      onRetry: () => ref.invalidate(dashboardStatsProvider),
      data: (st) => RecCard(
        onTap: () => context.go(AppRoutes.library),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${st.todayTotal}',
                      style: AppTextStyles.metric.copyWith(
                        color: c.textPrimary,
                      ),
                    ),
                    TextSpan(
                      text: '  ${s.summaryToday}',
                      style: AppTextStyles.label.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    TextSpan(
                      text: '   ${s.summaryShipment} ${st.todayShipments}',
                      style: AppTextStyles.label.copyWith(color: c.shipment),
                    ),
                    TextSpan(
                      text: ' · ${s.summaryReturn} ${st.todayReturns}',
                      style: AppTextStyles.label.copyWith(
                        color: c.returnInspection,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (st.disputedCount > 0)
              RecTag(
                label: '${s.tagDisputed} ${st.disputedCount}',
                tone: RecTone.danger,
              ),
          ],
        ),
      ),
    );
  }
}

/// 一行存储提示：空间要满了才显眼，平时保持安静。
class HomeStorageLine extends ConsumerWidget {
  const HomeStorageLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.colors;
    return AsyncValueView(
      value: ref.watch(homeStorageProvider),
      onRetry: () => ref.invalidate(homeStorageProvider),
      data: (h) {
        final ratio = h.snapshot.usedRatio;
        final tone = ratio > 0.9
            ? RecTone.danger
            : ratio > 0.75
                ? RecTone.warning
                : RecTone.neutral;
        final text = h.daysLeft == null
            ? s.storageUsed(
                formatBytes(h.snapshot.usedBytes),
                formatBytes(h.snapshot.totalBytes),
              )
            : s.storageDaysLeft(h.daysLeft!);
        return Row(
          children: [
            Icon(Icons.sd_storage_outlined, size: AppIconSizes.sm, color: tone.foreground(c)),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                text,
                style: AppTextStyles.caption.copyWith(
                  color: ratio > 0.75 ? tone.foreground(c) : c.textMuted,
                ),
              ),
            ),
            SizedBox(
              width: 72,
              child: RecProgressBar(value: ratio, tone: tone),
            ),
          ],
        );
      },
    );
  }
}

class HomeRecentList extends ConsumerWidget {
  const HomeRecentList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    return AsyncValueView(
      value: ref.watch(recentRecordingsProvider),
      onRetry: () => ref.invalidate(recentRecordingsProvider),
      data: (list) => list.isEmpty
          ? RecCard(
              child: RecEmptyState(
                icon: Icons.videocam_outlined,
                title: s.emptyLibraryTitle,
                message: s.emptyLibraryMessage,
              ),
            )
          : RecGroupedList(
              children: [
                for (final r in list) RecordingTile(recording: r),
              ],
            ),
    );
  }
}
