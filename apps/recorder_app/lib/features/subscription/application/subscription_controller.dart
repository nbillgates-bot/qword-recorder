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
      } else {
        final planName = await db.readSetting(_planKey);
        final expiresRaw = await db.readSetting(_expiresKey);
        final plan = SubscriptionPlan.values.asNameMap()[planName];
        final expires = DateTime.tryParse(expiresRaw ?? '');
        if (plan != null && expires != null) {
          state = SubscriptionStatus(plan: plan, expiresAt: expires);
        }
      }
    } on Object {
      // 读不到就免费，不阻塞启动。
    }
    // 本地值只负责「离线也认得出会员」；到期时间以商店为准，读完整理一次。
    await refreshEntitlement();
  }

  /// 向 App Store 核对当前权益，把本地记录对齐到真实到期时间。
  ///
  /// 商店回「没有有效订阅」时不动本地状态：离线、通道异常、首次启动都可能
  /// 短暂问不到，贸然清除会把付过费的用户误降级。真正的到期本地 `expiresAt`
  /// 就会挡住；退款/撤销由商店推 `revoked` 事件来收回。
  Future<void> refreshEntitlement() async {
    final StoreEntitlement? entitlement;
    try {
      entitlement = await ref.read(subscriptionStoreProvider).currentEntitlement();
    } on Object catch (e) {
      debugPrint('查询订阅权益失败，沿用本地状态：$e');
      return;
    }
    if (entitlement == null) return;
    final current = state;
    if (current.plan == entitlement.plan &&
        current.expiresAt == entitlement.expiresAt) {
      return;
    }
    await _save(
      SubscriptionStatus.until(entitlement.plan, entitlement.expiresAt),
    );
  }

  void _onEvent(PurchaseEvent event) {
    // 结果同时发布成状态，页面声明式监听即可，不用轮询等待。
    ref.read(lastPurchaseEventProvider.notifier).set(event);
    switch (event.kind) {
      case PurchaseEventKind.granted:
        final plan = event.plan;
        if (plan == null) return;
        final expires = event.expiresAt;
        if (expires != null) {
          // 商店给了真实到期时间：直接采用，续期时自动往后推。
          unawaited(_save(SubscriptionStatus.until(plan, expires)));
        } else {
          // 老桥接没给到期时间，才退回按档位天数推算。
          unawaited(_grant(plan));
        }
      case PurchaseEventKind.revoked:
        unawaited(_save(SubscriptionStatus.free));
      case PurchaseEventKind.pending:
      case PurchaseEventKind.canceled:
      case PurchaseEventKind.failed:
        break;
    }
  }

  /// 兜底授期：商店没给到期时间时按档位天数算。
  Future<void> _grant(SubscriptionPlan plan) async {
    final now = DateTime.now();
    // 续订时从当前有效期接着算，不把剩余天数抹掉。
    final base = state.isActiveAt(now) ? state.expiresAt! : now;
    await _save(state.granted(plan, base));
  }

  /// 落盘当前状态。免费态要把旧记录清空，否则重启又变成会员。
  Future<void> _save(SubscriptionStatus next) async {
    state = next;
    try {
      final db = ref.read(databaseProvider);
      final plan = next.plan;
      final expires = next.expiresAt;
      await db.writeSetting(_planKey, plan?.name ?? '');
      await db.writeSetting(_expiresKey, expires?.toIso8601String() ?? '');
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
    // 恢复流程里商店已经推了 restored 事件；再核对一次，防止事件漏掉。
    await refreshEntitlement();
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
