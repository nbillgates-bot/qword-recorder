import 'package:flutter/widgets.dart';

import '../tokens/dimensions.dart';

/// 自适应网格：按可用宽度自动决定列数。手机 2 列、电脑 4 列这类布局都用它，
/// 页面里不再自己写断点判断。
class RecAdaptiveGrid extends StatelessWidget {
  const RecAdaptiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 150,
    this.maxColumns = 4,
    this.spacing = AppSpacing.md,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = ((constraints.maxWidth + spacing) ~/
                  (minItemWidth + spacing))
              .clamp(1, maxColumns);
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final child in children)
                SizedBox(width: itemWidth, child: child),
            ],
          );
        },
      );
}
