import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';

/// 带浅色底的图标：列表行的类型图标、空状态的大图标等共用。
class RecIconBadge extends StatelessWidget {
  const RecIconBadge({
    super.key,
    required this.icon,
    this.tone = RecTone.neutral,
    this.size = AppIconSizes.md,
    this.isCircle = false,
  });

  final IconData icon;
  final RecTone tone;
  final double size;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background(c),
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : AppRadius.mdAll,
      ),
      child: Padding(
        padding: EdgeInsets.all(size * 0.4),
        child: Icon(icon, size: size, color: tone.foreground(c)),
      ),
    );
  }
}
