import 'subscription_plan.dart';

/// 当前会员状态。买断/授权的唯一判定条件就是 [expiresAt] 是否还在未来，
/// 不额外存一个 bool，免得两处状态打架。
final class SubscriptionStatus {
  const SubscriptionStatus({this.plan, this.expiresAt});

  static const free = SubscriptionStatus();

  final SubscriptionPlan? plan;
  final DateTime? expiresAt;

  bool isActiveAt(DateTime now) {
    final until = expiresAt;
    if (until == null) return false;
    return until.isAfter(now);
  }

  SubscriptionStatus granted(SubscriptionPlan p, DateTime from) =>
      SubscriptionStatus(
        plan: p,
        expiresAt: from.add(Duration(days: p.days)),
      );
}
