import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_data/rec_data.dart';

import 'app/app.dart';
import 'app/demo_seed.dart';
import 'app/providers.dart';
import 'features/subscription/application/subscription_controller.dart';

/// 启动初始化：打开数据库、准备设备 ID、首次启动灌入演示数据。
/// 失败时仍启动 App，界面会显示空数据，不会白屏。
Future<AppDatabase?> _initDatabase() async {
  try {
    final db = await AppDatabase.open();
    const key = 'deviceId';
    var deviceId = await db.readSetting(key);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = const IdGenerator().next();
      await db.writeSetting(key, deviceId);
    }
    final seeded = await db.readSetting('demoSeeded');
    if (seeded == null) {
      final repo = DriftRecordingRepository(db, deviceId: deviceId);
      for (final r in buildDemoRecordings(
        now: DateTime.now(),
        deviceId: deviceId,
      )) {
        await repo.save(r);
      }
      await repo.dispose();
      await db.writeSetting('demoSeeded', '1');
    }
    return db;
  } on Object catch (e) {
    debugPrint('数据库初始化失败：$e');
    return null;
  }
}

/// 本机 Documents 目录。录像是相对它保存的（见 rec_core 的 media_path），
/// iOS 换容器 UUID 后靠它重新拼出可用路径。
Future<String> _documentsPath() async {
  try {
    final docs = await const MethodChannel('recorder/preview')
        .invokeMethod<String>('getDocumentsPath');
    return docs ?? '';
  } on Object catch (e) {
    debugPrint('读取 Documents 路径失败：$e');
    return '';
  }
}

/// 调试用深链：qwordrec://inject 会用内置测试面单触发一次识别，
/// 让“识别 → 开录 → 切单”在没有真实相机时也能自动化验证。
Future<void> _handleDeepLink(String url, ProviderContainer container) async {
  if (!url.startsWith('qwordrec://') || !url.contains('inject')) return;
  final docs = await const MethodChannel('recorder/preview')
      .invokeMethod<String>('getDocumentsPath');
  final path = '${docs ?? ''}/label1.png';
  await const MethodChannel('recorder/methods')
      .invokeMethod<void>('injectFrame', {'path': path});
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await _initDatabase();
  final documentsPath = await _documentsPath();

  final container = ProviderContainer(
    overrides: [
      if (db != null) databaseProvider.overrideWithValue(db),
      documentsPathProvider.overrideWithValue(documentsPath),
    ],
  );

  // 订阅要先于界面建立：上一次会话没走完的交易会在启动时从商店推回来，
  // 等页面打开才监听就会漏掉，用户付了钱却仍是免费用户。
  container.read(subscriptionProvider);

  const link = MethodChannel('recorder/deeplink');
  link.setMethodCallHandler((call) async {
    if (call.method == 'open' && call.arguments is String) {
      unawaited(_handleDeepLink(call.arguments as String, container));
    }
    return null;
  });

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const RecorderApp(),
    ),
  );
}
