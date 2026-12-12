import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../app/routes.dart';
import '../../../l10n/strings_ext.dart';
import 'widgets/home_sections.dart';

/// 首页：主操作两块大按钮 → 查证据 → 今日摘要 → 存储提示 → 最近录像。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: AppBar(title: Text(s.homeGreeting)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                const HomeStartButtons(),
                const SizedBox(height: AppSpacing.xl),
                const HomeQuickFind(),
                const SizedBox(height: AppSpacing.lg),
                const HomeSummary(),
                const SizedBox(height: AppSpacing.sm),
                const HomeStorageLine(),
                const SizedBox(height: AppSpacing.xl),
                RecSectionHeader(
                  title: s.recentRecordings,
                  actionLabel: s.viewAll,
                  onAction: () => context.go(AppRoutes.library),
                ),
                const HomeRecentList(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
