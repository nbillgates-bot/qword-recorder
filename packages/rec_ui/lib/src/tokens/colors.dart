import 'package:flutter/material.dart';

/// 语义色。品牌色取自 QWORD 官网（www.qword.com）的 CSS 变量，
/// 组件只用语义名，不直接写色值。
@immutable
final class AppColors {
  const AppColors({
    required this.brand,
    required this.brandStrong,
    required this.brandSoft,
    required this.onBrand,
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.shipment,
    required this.returnInspection,
    required this.success,
    required this.warning,
    required this.danger,
    required this.recording,
    required this.preview,
    required this.onPreview,
  });

  final Color brand;

  /// 按下 / 强调态：官网 --brand-600。
  final Color brandStrong;

  /// 品牌浅底：官网 --brand-50。
  final Color brandSoft;
  final Color onBrand;
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  /// 发货 / 退货两种模式。发货用品牌橘，退货用中性深灰，保持整体只有一种品牌色。
  final Color shipment;
  final Color returnInspection;
  final Color success;
  final Color warning;
  final Color danger;

  /// 录制中指示（红点、计时、边框）。
  final Color recording;

  /// 相机预览区底色与其上的文字（水印预览），深浅主题都保持深色。
  final Color preview;
  final Color onPreview;

  /// 浅色：与官网一致的色值。
  static const light = AppColors(
    brand: Color(0xFFFF5A1F),
    brandStrong: Color(0xFFEA4A0E),
    brandSoft: Color(0xFFFFF5F0),
    onBrand: Color(0xFFFFFFFF),
    background: Color(0xFFFAFBFC),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF1F3F7),
    border: Color(0xFFE8EAF0),
    textPrimary: Color(0xFF15171C),
    textSecondary: Color(0xFF697285),
    textMuted: Color(0xFF8A93A3),
    shipment: Color(0xFFFF5A1F),
    returnInspection: Color(0xFF343A44),
    success: Color(0xFF1E9E5A),
    warning: Color(0xFFD99A00),
    danger: Color(0xFFD9363E),
    recording: Color(0xFFE5243B),
    preview: Color(0xFF15171C),
    onPreview: Color(0xFFFFFFFF),
  );

  /// 深色：保持同一套语义，橘色提亮以保证在深底上的对比度。
  static const dark = AppColors(
    brand: Color(0xFFFF7A45),
    brandStrong: Color(0xFFFF5A1F),
    brandSoft: Color(0xFF2A1A13),
    onBrand: Color(0xFF1A0E08),
    background: Color(0xFF101216),
    surface: Color(0xFF191C22),
    surfaceMuted: Color(0xFF232730),
    border: Color(0xFF2E333D),
    textPrimary: Color(0xFFF3F4F7),
    textSecondary: Color(0xFFAEB5C2),
    textMuted: Color(0xFF7C8494),
    shipment: Color(0xFFFF7A45),
    returnInspection: Color(0xFFC9D0DC),
    success: Color(0xFF3CC27E),
    warning: Color(0xFFF0B429),
    danger: Color(0xFFF0585F),
    recording: Color(0xFFFF4D5E),
    preview: Color(0xFF000000),
    onPreview: Color(0xFFFFFFFF),
  );
}
