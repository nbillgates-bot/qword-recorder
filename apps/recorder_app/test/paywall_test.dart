import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rec_data/rec_data.dart';
import 'package:rec_ui/rec_ui.dart';
import 'package:recorder_app/app/providers.dart';
import 'package:recorder_app/features/subscription/application/subscription_controller.dart';
import 'package:recorder_app/features/subscription/domain/subscription_plan.dart';
import 'package:recorder_app/features/subscription/domain/subscription_store.dart';
import 'package:recorder_app/features/subscription/presentation/paywall_page.dart';
import 'package:recorder_app/l10n/app_strings.dart';

const _s = AppStrings.zh;

/// 假商店：给三档商品，购买只记录调用。
class _Store implements SubscriptionStore {
  _Store(this._offers);

  final List<SubscriptionOffer> _offers;
  final bought = <SubscriptionPlan>[];

  @override
  Stream<PurchaseEvent> get events => const Stream.empty();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<SubscriptionOffer>> offers() async => _offers;

  @override
  Future<bool> buy(SubscriptionPlan plan) async {
    bought.add(plan);
    return true;
  }

  @override
  Future<void> restore() async {}

  @override
  Future<StoreEntitlement?> currentEntitlement() async => null;

  @override
  void dispose() {}
}

const _offers = [
  SubscriptionOffer(plan: SubscriptionPlan.monthly, priceLabel: '¥18.00', rawPrice: 18),
  SubscriptionOffer(plan: SubscriptionPlan.quarterly, priceLabel: '¥48.00', rawPrice: 48),
  SubscriptionOffer(plan: SubscriptionPlan.yearly, priceLabel: '¥168.00', rawPrice: 168),
];

Future<void> _pump(WidgetTester tester, Size size, SubscriptionStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(AppDatabase.memory()),
        subscriptionStoreProvider.overrideWithValue(store),
      ],
      // 必须套 App 主题：rec_ui 的 tokens 从 Theme extension 读，
      // 裸 MaterialApp 里 context.colors 会抛空。
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const PaywallPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手机宽度：三档价格都显示，不溢出', (tester) async {
    await _pump(tester, const Size(390, 844), _Store(_offers));

    expect(find.text(_s.proMonthly), findsOneWidget);
    expect(find.text(_s.proQuarterly), findsOneWidget);
    expect(find.text(_s.proYearly), findsOneWidget);
    expect(find.text('¥18.00'), findsOneWidget);
    expect(find.text('¥168.00'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: '窄屏不应溢出');
  });

  testWidgets('窄屏 320 也不溢出', (tester) async {
    await _pump(tester, const Size(320, 640), _Store(_offers));
    expect(tester.takeException(), isNull);
  });

  testWidgets('点选年付后订阅，买的是年付', (tester) async {
    final store = _Store(_offers);
    await _pump(tester, const Size(390, 844), store);

    await tester.tap(find.text(_s.proYearly));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, _s.proSubscribe));
    await tester.pump();

    expect(store.bought, [SubscriptionPlan.yearly]);
  });

  testWidgets('商品查询为空时给出上架提示，不显示订阅按钮', (tester) async {
    await _pump(tester, const Size(390, 844), _Store(const []));
    expect(find.text(_s.proUnavailable), findsOneWidget);
    expect(find.widgetWithText(TextButton, _s.proSubscribe), findsNothing);
  });
}
