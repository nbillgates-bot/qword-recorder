import 'subscription_plan.dart';

/// 一档可售商品。价格文案由商店给（含货币符号、本地化），不做前端拼算。
final class SubscriptionOffer {
  const SubscriptionOffer({
    required this.plan,
    required this.priceLabel,
    this.rawPrice = 0,
  });

  final SubscriptionPlan plan;
  final String priceLabel;

  /// 商店返回的数值价格，用于算“每月折算”这类展示。
  final double rawPrice;
}

enum PurchaseEventKind { pending, granted, canceled, failed }

/// 购买结果。商店是异步的，真正的结果从这个事件流回来。
final class PurchaseEvent {
  const PurchaseEvent(this.kind, {this.plan, this.message});

  final PurchaseEventKind kind;
  final SubscriptionPlan? plan;

  /// 失败原因（商店原文），只用于展示和排查。
  final String? message;
}

/// 商店抽象。真机上走 StoreKit / Google Play，测试和预览用假实现，
/// 不把 in_app_purchase 的类型漏进业务层。
abstract class SubscriptionStore {
  /// 当前设备是否支持内购（太老的系统、网页版为 false）。
  Future<bool> isAvailable();

  /// 查询在售商品。返回空表示后台没配置或还没通过审核。
  Future<List<SubscriptionOffer>> offers();

  /// 发起购买。返回 false 表示请求根本没发出去（未配置、被风控等）；
  /// 真正的结果通过 [events] 回来。
  Future<bool> buy(SubscriptionPlan plan);

  /// 恢复已购买的订阅（换机、重装后使用）。
  Future<void> restore();

  /// 购买结果事件流。
  Stream<PurchaseEvent> get events;

  void dispose();
}
