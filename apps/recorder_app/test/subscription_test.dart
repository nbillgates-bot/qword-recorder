import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rec_data/rec_data.dart';
import 'package:recorder_app/app/providers.dart';
import 'package:recorder_app/features/subscription/application/subscription_controller.dart';
import 'package:recorder_app/features/subscription/domain/subscription_plan.dart';
import 'package:recorder_app/features/subscription/domain/subscription_status.dart';
import 'package:recorder_app/features/subscription/domain/subscription_store.dart';

/// 假商店：手动往事件流里丢结果，模拟用户在 App Store 付款成功/取消。
class _FakeStore implements SubscriptionStore {
  _FakeStore({this.available = true});

  final bool available;
  final _events = StreamController<PurchaseEvent>.broadcast();
  final bought = <SubscriptionPlan>[];
  var restoreCount = 0;

  void emit(PurchaseEvent event) => _events.add(event);

  @override
  Stream<PurchaseEvent> get events => _events.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<List<SubscriptionOffer>> offers() async => const [];

  @override
  Future<bool> buy(SubscriptionPlan plan) async {
    bought.add(plan);
    return available;
  }

  @override
  Future<void> restore() async => restoreCount++;

  @override
  void dispose() => _events.close();
}

Future<ProviderContainer> _container(_FakeStore store, AppDatabase db) async {
  final c = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      subscriptionStoreProvider.overrideWithValue(store),
    ],
  );
  addTearDown(c.dispose);
  // 触发 build：读一次就会初始化事件订阅和持久化读取。
  c.read(subscriptionProvider);
  await Future<void>.delayed(Duration.zero);
  return c;
}

void main() {
  test('默认是免费用户，不能保存到相册', () async {
    final db = AppDatabase.memory();
    final c = await _container(_FakeStore(), db);
    expect(c.read(isSubscribedProvider), isFalse);
    expect(c.read(subscriptionProvider).expiresAt, isNull);
  });

  test('商店回执 granted 后变成会员，有效期按档位天数算', () async {
    final db = AppDatabase.memory();
    final store = _FakeStore();
    final c = await _container(store, db);
    final now = DateTime.now();

    store.emit(const PurchaseEvent(PurchaseEventKind.granted, plan: SubscriptionPlan.monthly));
    await Future<void>.delayed(Duration.zero);

    expect(c.read(isSubscribedProvider), isTrue);
    final status = c.read(subscriptionProvider);
    expect(status.plan, SubscriptionPlan.monthly);
    expect(status.expiresAt!.isAfter(now.add(const Duration(days: 29))), isTrue);
  });

  test('订阅状态落盘，重启后仍是会员', () async {
    final db = AppDatabase.memory();
    final store = _FakeStore();
    await _container(store, db);
    store.emit(const PurchaseEvent(PurchaseEventKind.granted, plan: SubscriptionPlan.yearly));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    // 新的容器 + 同一个数据库，等同于杀掉 App 再启动。
    final c2 = await _container(_FakeStore(), db);
    expect(c2.read(isSubscribedProvider), isTrue);
    expect(c2.read(subscriptionProvider).plan, SubscriptionPlan.yearly);
  });

  test('续订时在剩余有效期上加，不会把没到期的天数抹掉', () async {
    final db = AppDatabase.memory();
    final c = await _container(_FakeStore(), db);
    await c.read(subscriptionProvider.notifier).grantForTesting(SubscriptionPlan.monthly);
    final firstExpiry = c.read(subscriptionProvider).expiresAt!;

    await c.read(subscriptionProvider.notifier).grantForTesting(SubscriptionPlan.monthly);
    final secondExpiry = c.read(subscriptionProvider).expiresAt!;

    expect(secondExpiry.isAfter(firstExpiry), isTrue);
    expect(
      secondExpiry.difference(firstExpiry).inDays,
      SubscriptionPlan.monthly.days,
    );
  });

  test('买完发起购买会走到商店', () async {
    final db = AppDatabase.memory();
    final store = _FakeStore();
    final c = await _container(store, db);
    await c.read(subscriptionProvider.notifier).buy(SubscriptionPlan.quarterly);
    expect(store.bought, [SubscriptionPlan.quarterly]);
  });

  test('商店不可用时购买请求返回 false，状态不变', () async {
    final db = AppDatabase.memory();
    final store = _FakeStore(available: false);
    final c = await _container(store, db);
    final sent = await c.read(subscriptionProvider.notifier).buy(SubscriptionPlan.yearly);
    expect(sent, isFalse);
    expect(c.read(isSubscribedProvider), isFalse);
  });

  test('取消购买不会给会员', () async {
    final db = AppDatabase.memory();
    final store = _FakeStore();
    final c = await _container(store, db);
    store.emit(const PurchaseEvent(PurchaseEventKind.canceled, plan: SubscriptionPlan.monthly));
    await Future<void>.delayed(Duration.zero);
    expect(c.read(isSubscribedProvider), isFalse);
  });

  test('过期后重新变回免费用户', () {
    const expired = SubscriptionStatus(
      plan: SubscriptionPlan.monthly,
      expiresAt: null,
    );
    expect(expired.isActiveAt(DateTime.now()), isFalse);

    final past = DateTime.now().subtract(const Duration(days: 1));
    final status = SubscriptionStatus(plan: SubscriptionPlan.monthly, expiresAt: past);
    expect(status.isActiveAt(DateTime.now()), isFalse);
  });
}
