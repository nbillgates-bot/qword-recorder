import 'package:flutter/material.dart';

/// 字体层级。这里不带颜色，颜色由主题或组件按语义注入。
abstract final class AppTextStyles {
  static const display = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  static const title = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const subtitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  static const body = TextStyle(fontSize: 15, height: 1.45);

  static const label = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );

  static const caption = TextStyle(fontSize: 12, height: 1.35);

  /// 单号、时长、数字：等宽数字，列表里上下对齐。
  static const mono = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// 统计数字。
  static const metric = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
