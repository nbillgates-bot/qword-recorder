import 'package:flutter/material.dart';

import '../components/rec_card.dart';
import '../components/rec_section_header.dart';

/// 卡片内的分组列表，行之间自动加分隔线。设置页、最近录像等共用。
class RecGroupedList extends StatelessWidget {
  const RecGroupedList({super.key, required this.children, this.title});

  final List<Widget> children;

  /// 传入时在卡片上方显示分组标题。
  final String? title;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) RecSectionHeader(title: title!),
          RecCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      );
}
