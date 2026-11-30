import 'package:flutter/widgets.dart';

/// 间距：4 的倍数。
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  /// 页面左右边距。
  static const double page = lg;
}

/// 圆角取自官网 CSS 变量：--r-sm 8 / --r-md 12 / --r-lg 18 / --r-xl 26。
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 18;
  static const double xl = 26;
  static const double pill = 999;

  static const smAll = BorderRadius.all(Radius.circular(sm));
  static const mdAll = BorderRadius.all(Radius.circular(md));
  static const lgAll = BorderRadius.all(Radius.circular(lg));
  static const xlAll = BorderRadius.all(Radius.circular(xl));
  static const pillAll = BorderRadius.all(Radius.circular(pill));
}

abstract final class AppDurations {
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
}

abstract final class AppIconSizes {
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 40;
}

/// 布局断点。手机和电脑共用同一套页面，只按宽度切换布局。
abstract final class AppBreakpoints {
  static const double compact = 600;
  static const double medium = 1024;

  /// 内容区最大宽度，避免电脑大屏上一行拉得过长。
  static const double maxContentWidth = 1200;
}

enum WindowSize {
  compact,
  medium,
  expanded;

  static WindowSize fromWidth(double width) => width < AppBreakpoints.compact
      ? compact
      : width < AppBreakpoints.medium
          ? medium
          : expanded;

  static WindowSize of(BuildContext context) =>
      fromWidth(MediaQuery.sizeOf(context).width);

  bool get isCompact => this == compact;
  bool get isExpanded => this == expanded;
}
