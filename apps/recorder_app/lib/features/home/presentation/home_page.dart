import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../app/routes.dart';
import '../../../l10n/strings_ext.dart';
import 'widgets/home_sections.dart';

/// 首页：大标题 → 主操作两块大按钮 → 查证据 → 今日摘要 → 存储提示 → 最近录像。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            RecPageBody(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpacing.xl),
                  // 品牌标题：名字 + 一句话说明这个 App 干什么。
                  Text(
                    s.homeGreeting,
                    style: AppTextStyles.display.copyWith(color: c.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    s.homeSubtitle,
                    style: AppTextStyles.body.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.xl),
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
      ),
    );
  }
}
