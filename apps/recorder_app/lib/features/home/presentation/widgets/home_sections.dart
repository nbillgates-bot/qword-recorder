import 'dart:async';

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
import '../../../../shared/speaker.dart';
import '../../application/home_providers.dart';

/// 主操作：两块大按钮卡片。发货是品牌色主按钮，退货是深灰次按钮，
/// 高度、图标、说明文字都放大到一眼就能点中的程度。
class HomeStartButtons extends ConsumerWidget {
  const HomeStartButtons({super.key});

  /// 点下去先报一句就绪口令，再进录制页。用全 App 唯一的 speaker，
  /// 录制页里识别到单号后的「尾号××开始录制」也走这一条，不会两路抢着说话。
  void _start(BuildContext context, WidgetRef ref, RecordingKind kind) {
    final s = context.s;
    unawaited(
      ref
          .read(speakerProvider)
          .speak(
            kind == RecordingKind.shipment
                ? s.speakShipmentReady
                : s.speakReturnReady,
          ),
    );
    context.go(AppRoutes.recordWith(kind));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final isNarrow = constraints.maxWidth < 420;
      final children = [
        _StartAction(
          kind: RecordingKind.shipment,
          label: context.s.startShipment,
          hint: context.s.startShipmentHint,
          isPrimary: true,
          onTap: () => _start(context, ref, RecordingKind.shipment),
        ),
        _StartAction(
          kind: RecordingKind.returnInspection,
          label: context.s.startReturn,
          hint: context.s.startReturnHint,
          isPrimary: false,
          onTap: () => _start(context, ref, RecordingKind.returnInspection),
        ),
      ];
      if (isNarrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            children[0],
            const SizedBox(height: AppSpacing.md),
            children[1],
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: children[0]),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: children[1]),
          ],
        ),
      );
    },
  );
}

/// 一块主操作卡片。整块可点，不只是一个按钮，手机上更好按。
class _StartAction extends StatelessWidget {
  const _StartAction({
    required this.kind,
    required this.label,
    required this.hint,
    required this.isPrimary,
    required this.onTap,
  });

  final RecordingKind kind;
  final String label;
  final String hint;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = isPrimary ? c.brand : c.returnInspection;
    final fg = isPrimary ? c.onBrand : c.onBrand;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: bg,
        borderRadius: AppRadius.lgAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 图标和标题同一行：图标是引导，标题是主语，视线一次扫完。
                Row(
                  children: [
                    Icon(kind.icon, size: 36, color: fg),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 2,
                        style: AppTextStyles.title.copyWith(
                          color: fg,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  hint,
                  style: AppTextStyles.body.copyWith(
                    color: fg.withValues(alpha: 0.9),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 查证据：一个搜索框就够了。回车即搜，右侧扫码图标进入扫码查找。
/// 不再额外放“查证据”“扫码查找”两个按钮——它们和回车、和扫码图标完全重复。
class HomeQuickFind extends ConsumerStatefulWidget {
  const HomeQuickFind({super.key});

  @override
  ConsumerState<HomeQuickFind> createState() => _HomeQuickFindState();
}

class _HomeQuickFindState extends ConsumerState<HomeQuickFind> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final key = normalizeTrackingNo(raw);
    if (key.isEmpty) return;
    _controller.clear();
    FocusScope.of(context).unfocus();
    context.go(AppRoutes.libraryWith(key));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return RecSearchField(
      hint: s.searchHint,
      controller: _controller,
      onSubmitted: _submit,
      onScan: () => context.go(AppRoutes.libraryScan),
      scanTooltip: s.scanTooltip,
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
            Icon(
              Icons.sd_storage_outlined,
              size: AppIconSizes.sm,
              color: tone.foreground(c),
            ),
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
              children: [for (final r in list) RecordingTile(recording: r)],
            ),
    );
  }
}
