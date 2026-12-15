import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/subscription_plan.dart';
import '../domain/subscription_store.dart';

/// 走原生桥接（iOS 的 StoreKitBridge.swift）的商店实现。
///
/// 没有用 in_app_purchase 插件：它的新版头文件要求 Xcode 15 的平台宏，
/// 旧版又要求 iOS 17.4 的 StoreKit 2 接口，导致旧 Xcode 上根本编译不过。
/// 订阅只需要四件事，自己写桥接反而更稳、依赖更少。
class NativeSubscriptionStore implements SubscriptionStore {
  NativeSubscriptionStore({MethodChannel? methods, EventChannel? events})
      : _methods = methods ?? const MethodChannel('recorder/iap'),
        _events = events ?? const EventChannel('recorder/iap/events') {
    _sub = _events.receiveBroadcastStream().listen(
      _onNativeEvent,
      onError: (Object e) => _events_.add(
        PurchaseEvent(PurchaseEventKind.failed, message: '$e'),
      ),
    );
  }

  final MethodChannel _methods;
  final EventChannel _events;
  final _events_ = StreamController<PurchaseEvent>.broadcast();
  StreamSubscription<Object?>? _sub;

  /// 恢复购买的结束信号：StoreKit 只告诉我们“恢复流程跑完了”，
  /// 具体恢复了哪些是逐条推过来的。页面要等这个信号才能给结论。
  bool restoreFinished = false;

  @override
  Stream<PurchaseEvent> get events => _events_.stream;

  @override
  Future<bool> isAvailable() async {
    try {
      return await _methods.invokeMethod<bool>('isAvailable') ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<SubscriptionOffer>> offers() async {
    try {
      final raw = await _methods.invokeListMethod<Object?>(
        'queryProducts',
        SubscriptionPlan.allProductIds.toList(),
      );
      final list = <SubscriptionOffer>[];
      for (final item in raw ?? const <Object?>[]) {
        if (item is! Map) continue;
        final id = item['id'] as String?;
        final plan = id == null ? null : SubscriptionPlan.fromProductId(id);
        if (plan == null) continue;
        list.add(SubscriptionOffer(
          plan: plan,
          priceLabel: (item['price'] as String?) ?? '',
          rawPrice: (item['rawPrice'] as num?)?.toDouble() ?? 0,
        ));
      }
      list.sort((a, b) => a.plan.index.compareTo(b.plan.index));
      return list;
    } on Object catch (e) {
      debugPrint('查询订阅商品失败：$e');
      return const [];
    }
  }

  @override
  Future<bool> buy(SubscriptionPlan plan) async {
    try {
      await _methods.invokeMethod<void>('buy', plan.productId);
      return true;
    } on Object catch (e) {
      _events_.add(PurchaseEvent(PurchaseEventKind.failed, message: '$e'));
      return false;
    }
  }

  @override
  Future<void> restore() async {
    restoreFinished = false;
    try {
      // 原生侧等 AppStore.sync() + 权益查询都做完才返回，所以返回即可读状态，
      // 不需要页面再猜一个延时。
      await _methods.invokeMethod<Object?>('restore');
    } on Object catch (e) {
      _events_.add(PurchaseEvent(PurchaseEventKind.failed, message: '$e'));
      restoreFinished = true;
    }
  }

  @override
  Future<StoreEntitlement?> currentEntitlement() async {
    final raw = await _methods.invokeMapMethod<String, Object?>(
      'currentEntitlement',
    );
    if (raw == null) return null;
    final id = raw['productId'] as String?;
    final plan = id == null ? null : SubscriptionPlan.fromProductId(id);
    final expires = _parseDate(raw['expiresAt']);
    if (plan == null || expires == null) return null;
    return StoreEntitlement(plan: plan, expiresAt: expires);
  }

  DateTime? _parseDate(Object? raw) {
    // 原生一律给 ISO8601（带时区）。Dart 的 parse 直接认。
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }

  void _onNativeEvent(Object? raw) {
    if (raw is! Map) return;
    if (raw['type'] != 'iap') return;
    final productId = raw['productId'] as String?;
    final plan = productId == null ? null : SubscriptionPlan.fromProductId(productId);
    final expiresAt = _parseDate(raw['expiresAt']);
    switch (raw['status']) {
      case 'pending':
        _events_.add(PurchaseEvent(PurchaseEventKind.pending, plan: plan));
      case 'purchased':
      case 'restored':
      // StoreKit 2 的续期变更：订阅续上了，到期时间往后推。
      case 'updated':
        if (plan != null) {
          _events_.add(PurchaseEvent(
            PurchaseEventKind.granted,
            plan: plan,
            expiresAt: expiresAt,
          ));
        }
      case 'canceled':
        _events_.add(PurchaseEvent(PurchaseEventKind.canceled, plan: plan));
      // 退款撤销、自然过期：商店说没有权益了，立刻收回。
      case 'revoked':
      case 'expired':
        _events_.add(PurchaseEvent(PurchaseEventKind.revoked, plan: plan));
      case 'failed':
        _events_.add(PurchaseEvent(
          PurchaseEventKind.failed,
          plan: plan,
          message: raw['message'] as String?,
        ));
      case 'restoreFinished':
        restoreFinished = true;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _events_.close();
  }
}
