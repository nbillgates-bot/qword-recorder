import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';

import '../features/home/presentation/home_page.dart';
import '../features/legal/domain/legal_document.dart';
import '../features/legal/presentation/legal_page.dart';
import '../features/library/presentation/library_page.dart';
import '../features/library/presentation/recording_detail_page.dart';
import '../features/record/presentation/record_page.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/subscription/presentation/paywall_page.dart';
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
      // 订阅页同理，盖在导航之上；买完 pop(true) 回到原来的操作继续。
      GoRoute(
        path: AppRoutes.paywall,
        builder: (context, state) => const PaywallPage(),
      ),
      // 法律文本：从订阅页底部进来，读完返回。
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) =>
            const LegalPage(document: LegalDocument.privacy),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (context, state) =>
            const LegalPage(document: LegalDocument.terms),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
