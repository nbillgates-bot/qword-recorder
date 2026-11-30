import 'package:flutter/material.dart';

import '../tokens/colors.dart';
import '../tokens/dimensions.dart';

/// 挂在 ThemeData 上的 tokens，组件通过 context.tokens 读取，
/// 这样浅色/深色切换时所有组件自动跟随。
@immutable
class RecTokens extends ThemeExtension<RecTokens> {
  const RecTokens({required this.colors});

  final AppColors colors;

  @override
  RecTokens copyWith({AppColors? colors}) =>
      RecTokens(colors: colors ?? this.colors);

  /// 主题切换不做颜色插值，直接切换，避免为每个色值写 lerp。
  @override
  RecTokens lerp(RecTokens? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension RecTokensContext on BuildContext {
  RecTokens get tokens => Theme.of(this).extension<RecTokens>()!;

  AppColors get colors => tokens.colors;

  WindowSize get windowSize => WindowSize.of(this);
}
