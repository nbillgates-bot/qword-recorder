import 'package:flutter/widgets.dart';

import 'app_strings.dart';

/// 页面统一通过 context.s 取文案。以后接入多语言只改这里。
extension AppStringsContext on BuildContext {
  AppStrings get s => AppStrings.zh;
}
