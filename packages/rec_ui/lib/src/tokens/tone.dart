import 'package:flutter/material.dart';

import 'colors.dart';

/// 组件的语气色。标签、统计块、图标底色等共用，避免每个组件各自挑颜色。
enum RecTone {
  neutral,
  brand,
  shipment,
  returnInspection,
  success,
  warning,
  danger;

  Color foreground(AppColors c) => switch (this) {
        neutral => c.textSecondary,
        brand => c.brand,
        shipment => c.shipment,
        returnInspection => c.returnInspection,
        success => c.success,
        warning => c.warning,
        danger => c.danger,
      };

  /// 浅底色：前景色降低不透明度，深浅主题都适用。
  Color background(AppColors c) => this == neutral
      ? c.surfaceMuted
      : foreground(c).withValues(alpha: 0.12);
}
