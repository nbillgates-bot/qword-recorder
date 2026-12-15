import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../app/routes.dart';
import '../../../l10n/app_strings.dart';
import '../../../l10n/strings_ext.dart';
import '../application/subscription_controller.dart';
import '../domain/subscription_plan.dart';
import '../domain/subscription_store.dart';

/// 订阅页。保存到相册前用它拦截：未订阅时进来选档位，已订阅时显示有效期。
///
/// 做成页面而不是弹窗：三档价格 + 条款要读，弹窗在手机上挤不开，
/// 而且 App Store 审核要求订阅条款醒目可读。
class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({super.key});

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  SubscriptionPlan _selected = SubscriptionPlan.quarterly;
  List<SubscriptionOffer>? _offers;
  bool _busy = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    // 进页面先按商店对一次权益，显示的到期时间才不会过期。
    unawaited(ref.read(subscriptionProvider.notifier).refreshEntitlement());
    final offers =
        await ref.read(subscriptionProvider.notifier).offers();
    if (!mounted) return;
    setState(() {
      _offers = offers;
      // 商店返回什么就默认选什么，避免默认选项根本没有商品。
      if (offers.isNotEmpty) _selected = offers.first.plan;
    });
  }

  Future<void> _subscribe() async {
    final s = context.s;
    setState(() {
      _busy = true;
      _notice = null;
    });
    final sent = await ref.read(subscriptionProvider.notifier).buy(_selected);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = sent ? s.proPending : s.proUnavailable;
    });
  }

  /// 购买结果由控制器发布成状态，这里只负责翻译成提示和收尾。
  /// 不用轮询等待：轮询既浪费一帧一帧的重建，也会在页面关掉后留下定时器。
  void _onPurchaseEvent(PurchaseEvent? event) {
    if (event == null || !mounted) return;
    final s = context.s;
    final message = switch (event.kind) {
      PurchaseEventKind.granted => s.proGranted,
      PurchaseEventKind.canceled => s.proCanceled,
      PurchaseEventKind.failed => s.proFailed,
      PurchaseEventKind.pending => s.proPending,
      PurchaseEventKind.revoked => s.proRevoked,
    };
    setState(() => _notice = message);
    // 买成功就退回去，用户原来要做的操作（保存到相册）接着走。
    if (event.kind == PurchaseEventKind.granted) {
      Navigator.of(context).maybePop(true);
    }
  }

  Future<void> _restore() async {
    final s = context.s;
    setState(() {
      _busy = true;
      _notice = null;
    });
    // 原生侧等系统同步和权益查询都做完才返回，这里不用再猜延时。
    await ref.read(subscriptionProvider.notifier).restore();
    if (!mounted) return;
    final active = ref.read(isSubscribedProvider);
    setState(() {
      _busy = false;
      _notice = active ? s.proRestored : s.proNothingToRestore;
    });
    if (active) unawaited(Navigator.of(context).maybePop(true));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final status = ref.watch(subscriptionProvider);
    final active = status.isActiveAt(DateTime.now());
    ref.listen(lastPurchaseEventProvider, (_, event) => _onPurchaseEvent(event));
    return Scaffold(
      appBar: AppBar(title: Text(s.proTitle)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                RecCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const RecIconBadge(
                            icon: Icons.workspace_premium_outlined,
                            tone: RecTone.brand,
                            size: AppIconSizes.xl,
                            isCircle: true,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.proTitle, style: AppTextStyles.title),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  s.proSubtitle,
                                  style: AppTextStyles.caption
                                      .copyWith(color: c.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _Feature(icon: Icons.download_outlined, text: s.proFeatureSave),
                      _Feature(icon: Icons.hd_outlined, text: s.proFeatureKeep),
                      _Feature(icon: Icons.shield_outlined, text: s.proFeatureSupport),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (active) _activeCard(context, s, status.expiresAt) else ..._picker(s),
                if (_notice != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    _notice!,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(color: c.textSecondary),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Text(
                  s.proTerms,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(color: c.textMuted),
                ),
                const SizedBox(height: AppSpacing.xs),
                // App Store 对自动续期订阅的硬性要求：订阅页要能直接读到
                // 隐私政策和用户协议（EULA）。
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    RecButton(
                      label: s.legalPrivacy,
                      variant: RecButtonVariant.text,
                      onPressed: () => context.push(AppRoutes.privacy),
                    ),
                    RecButton(
                      label: s.legalTerms,
                      variant: RecButtonVariant.text,
                      onPressed: () => context.push(AppRoutes.terms),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                RecButton(
                  label: s.proRestore,
                  variant: RecButtonVariant.text,
                  onPressed: _busy ? null : _restore,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _activeCard(BuildContext context, AppStrings s, DateTime? until) =>
      RecCard(
        child: Column(
          children: [
            Text(
              s.proAlreadyActive,
              style: AppTextStyles.subtitle,
            ),
            if (until != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                s.proExpiresAt(formatDate(until)),
                style: AppTextStyles.caption
                    .copyWith(color: context.colors.textSecondary),
              ),
            ],
          ],
        ),
      );

  List<Widget> _picker(AppStrings s) {
    final offers = _offers;
    if (offers == null) {
      return [
        const Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (offers.isEmpty) {
      return [
        RecCard(
          child: Text(
            s.proUnavailable,
            style: AppTextStyles.caption,
          ),
        ),
      ];
    }
    return [
      for (final o in offers) ...[
        _PlanTile(
          offer: o,
          isSelected: o.plan == _selected,
          onTap: () => setState(() => _selected = o.plan),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      const SizedBox(height: AppSpacing.sm),
      RecButton(
        label: s.proSubscribe,
        size: RecButtonSize.large,
        expand: true,
        isLoading: _busy,
        onPressed: _busy ? null : _subscribe,
      ),
    ];
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: AppIconSizes.md, color: c.success),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.body.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一档价格卡片。选中态用品牌色描边 + 浅底，未选中的只有描边。
class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.offer,
    required this.isSelected,
    required this.onTap,
  });

  final SubscriptionOffer offer;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final label = switch (offer.plan) {
      SubscriptionPlan.monthly => s.proMonthly,
      SubscriptionPlan.quarterly => s.proQuarterly,
      SubscriptionPlan.yearly => s.proYearly,
    };
    return Material(
      color: isSelected ? c.brandSoft : c.surface,
      borderRadius: AppRadius.lgAll,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.lgAll,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgAll,
            border: Border.all(
              color: isSelected ? c.brand : c.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: AppIconSizes.md,
                color: isSelected ? c.brand : c.textMuted,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(label, style: AppTextStyles.subtitle),
                        if (offer.plan == SubscriptionPlan.yearly) ...[
                          const SizedBox(width: AppSpacing.sm),
                          RecTag(
                            label: s.proYearlyHint,
                            tone: RecTone.brand,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      s.proPerMonth(_perMonth(offer)),
                      style: AppTextStyles.caption.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Text(
                offer.priceLabel,
                style: AppTextStyles.mono.copyWith(color: c.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 折算到每月，让三档能直接横向比较。
  String _perMonth(SubscriptionOffer o) {
    final months = switch (o.plan) {
      SubscriptionPlan.monthly => 1,
      SubscriptionPlan.quarterly => 3,
      SubscriptionPlan.yearly => 12,
    };
    final per = o.rawPrice / months;
    return per.toStringAsFixed(per < 10 ? 1 : 0);
  }
}
