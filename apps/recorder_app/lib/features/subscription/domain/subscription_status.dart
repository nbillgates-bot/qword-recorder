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

  /// 商店给了到期时间就用它，这是唯一权威的值。
  static SubscriptionStatus until(SubscriptionPlan p, DateTime expiry) =>
      SubscriptionStatus(plan: p, expiresAt: expiry);

  /// 商店没给到期时间时的兜底：按档位天数从某一刻起算。
  SubscriptionStatus granted(SubscriptionPlan p, DateTime from) =>
      until(p, from.add(Duration(days: p.days)));
}
