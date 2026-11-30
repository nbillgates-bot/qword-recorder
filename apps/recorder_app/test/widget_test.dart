import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recorder_app/app/app.dart';
import 'package:recorder_app/l10n/app_strings.dart';

const _s = AppStrings.zh;
const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

/// 按指定逻辑尺寸启动 App。手机走底部导航，电脑走侧边导航。
Future<void> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: RecorderApp()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手机：首页 + 底部导航', (tester) async {
    await _pumpApp(tester, _phone);
    expect(find.text(_s.homeGreeting), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('手机：点底部导航进入证据库', (tester) async {
    await _pumpApp(tester, _phone);
    await tester.tap(find.widgetWithText(NavigationDestination, _s.navLibrary));
    await tester.pumpAndSettle();
    expect(find.text(_s.searchHint), findsOneWidget);
  });

  testWidgets('电脑：侧边导航，点击进入证据库', (tester) async {
    await _pumpApp(tester, _desktop);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text(_s.navLibrary),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_s.searchHint), findsOneWidget);
  });
}
