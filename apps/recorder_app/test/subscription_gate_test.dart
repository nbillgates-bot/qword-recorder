import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:recorder_app/app/routes.dart';
import 'package:recorder_app/features/subscription/application/subscription_controller.dart';
import 'package:recorder_app/features/subscription/application/subscription_gate.dart';
import 'package:recorder_app/l10n/app_strings.dart';

const _s = AppStrings.zh;

/// 会员入口的唯一实现：未订阅必须弹订阅页，返回结果决定原操作是否继续。
/// 保存到相册和分享都走它，这里钉住三种结果，避免以后又有人复制一份判断逻辑。
void main() {
  /// [choice] 是订阅页上点的按钮：buy → pop(true)，cancel → 系统返回。
  Future<({bool passed, bool sawPaywall})> runGate(
    WidgetTester tester, {
    required bool subscribed,
    String? choice,
  }) async {
    var passed = false;
    var sawPaywall = false;
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async {
                  passed = await ensureSubscribed(context, ref);
                },
                child: const Text('action'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.paywall,
          builder: (context, state) {
            sawPaywall = true;
            return Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => context.pop(true),
                    child: const Text('buy'),
                  ),
                  TextButton(
                    onPressed: () => context.pop(false),
                    child: const Text('cancel'),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [isSubscribedProvider.overrideWithValue(subscribed)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('action'));
    await tester.pumpAndSettle();
    if (choice != null) {
      // 未订阅才会到订阅页；点了对应按钮后返回原页面。
      expect(find.text(choice), findsOneWidget);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(find.text('action'), findsOneWidget);
    }
    return (passed: passed, sawPaywall: sawPaywall);
  }

  testWidgets('已订阅：不弹订阅页，直接放行', (tester) async {
    final r = await runGate(tester, subscribed: true);
    expect(r.passed, isTrue);
    expect(r.sawPaywall, isFalse);
  });

  testWidgets('未订阅买成：订阅页 pop(true)，原操作继续', (tester) async {
    final r = await runGate(tester, subscribed: false, choice: 'buy');
    expect(r.sawPaywall, isTrue);
    expect(r.passed, isTrue);
  });

  testWidgets('未订阅但用户放弃：不放行，不继续操作', (tester) async {
    final r = await runGate(tester, subscribed: false, choice: 'cancel');
    expect(r.sawPaywall, isTrue);
    expect(r.passed, isFalse);
  });

  testWidgets('订阅页的标题和卖点提到保存和分享', (tester) async {
    expect(_s.proPaywallTitle, contains('分享'));
    expect(_s.proFeatureSave, contains('微信'));
  });
}
