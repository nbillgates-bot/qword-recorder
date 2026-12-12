import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_ui/rec_ui.dart';

import '../features/record/application/record_controller.dart';
import '../l10n/strings_ext.dart';
import 'routes.dart';

/// 主导航外壳。导航项顺序必须与 router.dart 中的 branches 一致。
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      onSelect: (i) => _select(context, ref, i),
      body: navigationShell,
    );
  }

  /// 离开录制页时如果还在录，先问一句：停止录制再走，还是留下继续录。
  /// 直接切走会让用户以为还在录，实际画面已经没了，视频也断在那里。
  Future<void> _select(BuildContext context, WidgetRef ref, int index) async {
    final leavingRecord =
        navigationShell.currentIndex == AppTabs.record && index != AppTabs.record;
    final isRecording = ref.read(recordControllerProvider).isRecording;

    if (leavingRecord && isRecording) {
      final choice = await _confirmLeaveRecording(context);
      if (choice == null) return; // 取消切换，留在当前页
      if (choice) {
        ref.read(recordControllerProvider.notifier).stop();
      }
    }

    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  /// true = 停止录制并离开，false = 保持录制并离开，null = 取消切换。
  Future<bool?> _confirmLeaveRecording(BuildContext context) {
    final s = context.s;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.leaveRecordingTitle),
        content: Text(s.leaveRecordingMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.leaveStopRecording),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.leaveKeepRecording),
          ),
        ],
      ),
    );
  }
}
