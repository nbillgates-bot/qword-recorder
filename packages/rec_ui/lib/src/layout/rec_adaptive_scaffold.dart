import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';

class RecDestination {
  const RecDestination({
    required this.icon,
    required this.label,
    IconData? selectedIcon,
  }) : selectedIcon = selectedIcon ?? icon;

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// 自适应外壳：手机（compact）用底部导航，平板和电脑用侧边导航，
/// 宽屏（expanded）侧边导航展开显示文字。页面内容 body 两端共用。
class RecAdaptiveScaffold extends StatelessWidget {
  const RecAdaptiveScaffold({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.body,
    this.railLeading,
    this.floatingAction,
  });

  final List<RecDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget body;

  /// 侧边导航顶部，通常放 Logo 或“开始录制”按钮。
  final Widget? railLeading;
  final Widget? floatingAction;

  @override
  Widget build(BuildContext context) {
    final size = context.windowSize;
    if (size.isCompact) {
      return Scaffold(
        body: body,
        floatingActionButton: floatingAction,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelect,
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      );
    }
    return Scaffold(
      floatingActionButton: floatingAction,
      body: Row(
        children: [
          SafeArea(
            right: false,
            child: NavigationRail(
              extended: size.isExpanded,
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelect,
              leading: railLeading,
              labelType: size.isExpanded
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// 页面内容区：限制最大宽度并加统一左右边距，电脑大屏上不会被拉得过宽。
class RecPageBody extends StatelessWidget {
  const RecPageBody({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: Padding(
            padding: padding ??
                const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: child,
          ),
        ),
      );
}
