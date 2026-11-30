import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/tone.dart';
import '../tokens/typography.dart';

/// 进度条：存储占用、免费额度等。语气色由调用方按业务阈值决定。
class RecProgressBar extends StatelessWidget {
  const RecProgressBar({
    super.key,
    required this.value,
    this.label,
    this.trailing,
    this.tone = RecTone.brand,
  });

  /// 0~1，超出范围会被截断。
  final double value;
  final String? label;
  final String? trailing;
  final RecTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final caption = AppTextStyles.caption.copyWith(color: c.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null || trailing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              children: [
                Expanded(child: Text(label ?? '', style: caption)),
                if (trailing != null) Text(trailing!, style: caption),
              ],
            ),
          ),
        ClipRRect(
          borderRadius: AppRadius.pillAll,
          child: LinearProgressIndicator(
            value: value.clamp(0, 1),
            minHeight: 6,
            color: tone.foreground(c),
            backgroundColor: c.surfaceMuted,
          ),
        ),
      ],
    );
  }
}
