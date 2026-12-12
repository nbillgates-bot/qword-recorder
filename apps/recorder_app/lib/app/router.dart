import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';

import '../features/home/presentation/home_page.dart';
import '../features/library/presentation/library_page.dart';
import '../features/library/presentation/recording_detail_page.dart';
import '../features/record/presentation/record_page.dart';
import '../features/settings/presentation/settings_page.dart';
import 'app_shell.dart';
import 'routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.home,
              builder: (context, state) => const HomePage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.record,
              builder: (context, state) => RecordPage(
                initialKind:
                    AppRoutes.parseKind(state.uri.queryParameters['kind']),
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.library,
              builder: (context, state) => LibraryPage(
                initialKeyword: state.uri.queryParameters['q'],
                autofocusSearch: state.uri.queryParameters['scan'] == '1',
              ),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.settings,
              builder: (context, state) => const SettingsPage(),
            ),
          ]),
        ],
      ),
      // 录像详情是全屏页，盖在导航之上，返回即回到列表。
      GoRoute(
        path: AppRoutes.recordingDetail,
        builder: (context, state) => RecordingDetailPage(
          recording: state.extra! as Recording,
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
