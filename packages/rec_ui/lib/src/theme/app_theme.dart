import 'package:flutter/material.dart';

import '../tokens/colors.dart';
import '../tokens/dimensions.dart';
import '../tokens/typography.dart';
import 'tokens_ext.dart';

/// 由 tokens 生成 ThemeData。Material 组件的默认样式在这里统一，
/// 业务代码不再单独设置颜色和形状。
abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.light, Brightness.light);

  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: c.brand,
      brightness: brightness,
    ).copyWith(
      primary: c.brand,
      onPrimary: c.onBrand,
      surface: c.surface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      surfaceContainerHighest: c.surfaceMuted,
      outline: c.border,
      outlineVariant: c.border,
      error: c.danger,
    );
    final indicator = c.brand.withValues(alpha: 0.12);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      textTheme: _textTheme(c),
      extensions: [RecTokens(colors: c)],
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: c.border),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: const OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
        hintStyle: AppTextStyles.body.copyWith(color: c.textMuted),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTextStyles.title.copyWith(color: c.textPrimary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        indicatorColor: indicator,
        elevation: 0,
        height: 64,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.surface,
        indicatorColor: indicator,
      ),
    );
  }

  static TextTheme _textTheme(AppColors c) => TextTheme(
        headlineMedium: AppTextStyles.display.copyWith(color: c.textPrimary),
        titleLarge: AppTextStyles.title.copyWith(color: c.textPrimary),
        titleMedium: AppTextStyles.subtitle.copyWith(color: c.textPrimary),
        bodyLarge: AppTextStyles.body.copyWith(color: c.textPrimary),
        bodyMedium: AppTextStyles.body.copyWith(color: c.textPrimary),
        bodySmall: AppTextStyles.caption.copyWith(color: c.textSecondary),
        labelLarge: AppTextStyles.label.copyWith(color: c.textPrimary),
        labelSmall: AppTextStyles.caption.copyWith(color: c.textMuted),
      );
}
