import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_ui/rec_ui.dart';

import '../l10n/app_strings.dart';
import 'recording_guard.dart';
import 'router.dart';

class RecorderApp extends ConsumerWidget {
  const RecorderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // 防打扰要感知前后台切换，必须挂在路由之上，不能放在录制页里。
    return RecordingGuard(
      child: MaterialApp.router(
        title: AppStrings.zh.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        routerConfig: router,
      ),
    );
  }
}
