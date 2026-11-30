import 'package:rec_core/rec_core.dart';

/// 路由路径集中定义。页面跳转只用这里的常量和方法，不手写字符串。
abstract final class AppRoutes {
  static const home = '/home';
  static const record = '/record';
  static const library = '/library';
  static const settings = '/settings';

  static String recordWith(RecordingKind kind) => '$record?kind=${kind.name}';

  static RecordingKind? parseKind(String? name) =>
      name == null ? null : RecordingKind.values.asNameMap()[name];
}
