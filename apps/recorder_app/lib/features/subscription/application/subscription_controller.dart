import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/subscription_plan.dart';
import '../domain/subscription_status.dart';
import '../domain/subscription_store.dart';
import 'native_subscription_store.dart';

/// 商店实例。启动即创建：购买结果可能在上一轮会话里没走完，
/// 越早订阅流越不会漏，所以这里不能等页面打开才初始化。
final subscriptionStoreProvider = Provider<SubscriptionStore>((ref) {
  final store = NativeSubscriptionStore();
  ref.onDispose(store.dispose);
  return store;
});

/// 订阅状态。持久化到 app_settings：没网时也要能判断是否已付费，
/// 否则用户断网就变成免费用户、保存到相册又被拦住。
class SubscriptionController extends Notifier<SubscriptionStatus> {
  static const _planKey = 'subscription.plan';
  static const _expiresKey = 'subscription.expiresAt';
  static const _legacyKey = 'subscription.unlocked';

  StreamSubscription<PurchaseEvent>? _sub;


  @override
  SubscriptionStatus build() {
    Future.microtask(_load);
    final store = ref.read(subscriptionStoreProvider);
    _sub = store.events.listen(_onEvent);
    ref.onDispose(() => _sub?.cancel());
    return SubscriptionStatus.free;
  }

  bool get isActive => state.isActiveAt(DateTime.now());

  Future<void> _load() async {
    try {
      final db = ref.read(databaseProvider);
      // 早期版本只用过一个 unlocked 标记，读到时按永久授权处理，
      // 免得已经付过费的老用户被降级。
      final legacy = await db.readSetting(_legacyKey);
      if (legacy == '1') {
        state = SubscriptionStatus(expiresAt: DateTime(2100));
        return;
      }
      final planName = await db.readSetting(_planKey);
      final expiresRaw = await db.readSetting(_expiresKey);
      final plan = SubscriptionPlan.values.asNameMap()[planName];
      final expires = DateTime.tryParse(expiresRaw ?? '');
      if (plan != null && expires != null) {
        state = SubscriptionStatus(plan: plan, expiresAt: expires);
      }
    } on Object {
      // 读不到就免费，不阻塞启动。
    }
  }

  void _onEvent(PurchaseEvent event) {
    // 结果同时发布成状态，页面声明式监听即可，不用轮询等待。
    ref.read(lastPurchaseEventProvider.notifier).set(event);
    if (event.kind == PurchaseEventKind.granted) {
      final plan = event.plan;
      if (plan == null) return;
      _grant(plan);
    }
  }

  Future<void> _grant(SubscriptionPlan plan) async {
    final now = DateTime.now();
    // 续订时从当前有效期接着算，不把剩余天数抹掉。
    final base = state.isActiveAt(now) ? state.expiresAt! : now;
    state = state.granted(plan, base);
    try {
      final db = ref.read(databaseProvider);
      await db.writeSetting(_planKey, plan.name);
      await db.writeSetting(_expiresKey, state.expiresAt!.toIso8601String());
    } on Object catch (e) {
      debugPrint('订阅状态保存失败：$e');
    }
  }

  Future<List<SubscriptionOffer>> offers() =>
      ref.read(subscriptionStoreProvider).offers();

  /// 发起购买。返回 false 表示请求没发出去，页面据此提示。
  Future<bool> buy(SubscriptionPlan plan) {
    ref.read(lastPurchaseEventProvider.notifier).set(null);
    return ref.read(subscriptionStoreProvider).buy(plan);
  }

  Future<void> restore() async {
    ref.read(lastPurchaseEventProvider.notifier).set(null);
    await ref.read(subscriptionStoreProvider).restore();
  }

  /// 仅测试与本地预览使用：直接授期，不经过商店。
  @visibleForTesting
  Future<void> grantForTesting(SubscriptionPlan plan) => _grant(plan);
}

final subscriptionProvider =
    NotifierProvider<SubscriptionController, SubscriptionStatus>(
  SubscriptionController.new,
);

/// 最近一次购买结果。null 表示还没结果；页面监听它来提示成功/取消/失败。
class LastPurchaseEventNotifier extends Notifier<PurchaseEvent?> {
  @override
  PurchaseEvent? build() => null;

  void set(PurchaseEvent? event) => state = event;
}

final lastPurchaseEventProvider =
    NotifierProvider<LastPurchaseEventNotifier, PurchaseEvent?>(
  LastPurchaseEventNotifier.new,
);

/// 是否已付费。保存到相册这类付费能力统一看这个值。
final isSubscribedProvider = Provider<bool>((ref) {
  final status = ref.watch(subscriptionProvider);
  return status.isActiveAt(DateTime.now());
});
