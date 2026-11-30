import 'package:flutter/material.dart';

import '../tokens/dimensions.dart';

/// 卡片容器。外观来自主题的 cardTheme，这里只负责点击和内边距。
class RecCard extends StatelessWidget {
  const RecCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}
