import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_ui/rec_ui.dart';

import '../l10n/strings_ext.dart';

/// 主导航外壳。导航项顺序必须与 router.dart 中的 branches 一致。
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return RecAdaptiveScaffold(
      destinations: [
        RecDestination(
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
          label: s.navHome,
        ),
        RecDestination(
          icon: Icons.videocam_outlined,
          selectedIcon: Icons.videocam_rounded,
          label: s.navRecord,
        ),
        RecDestination(
          icon: Icons.video_library_outlined,
          selectedIcon: Icons.video_library_rounded,
          label: s.navLibrary,
        ),
        RecDestination(
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings_rounded,
          label: s.navSettings,
        ),
      ],
      selectedIndex: navigationShell.currentIndex,
      onSelect: (i) => navigationShell.goBranch(
        i,
        initialLocation: i == navigationShell.currentIndex,
      ),
      body: navigationShell,
    );
  }
}
