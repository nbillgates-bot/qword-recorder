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

  /// 证据库并带上关键词，进入后直接显示该单号的录像。
  static String libraryWith(String keyword) =>
      '$library?q=${Uri.encodeQueryComponent(keyword)}';

  /// 证据库并直接聚焦扫码输入，供首页“扫码查找”使用。
  static const libraryScan = '$library?scan=1';

  /// 录像详情（播放）。全屏页，不占导航分支，返回时回到来的那一页。
  static const recordingDetail = '/recording';

  /// 订阅页。保存到相册等会员能力前置拦截，购买成功返回 true。
  static const paywall = '/paywall';

  /// 隐私政策 / 用户协议。App 内自带，订阅页底部可随时打开。
  static const privacy = '/privacy';
  static const terms = '/terms';
}

/// 底部/侧边导航的序号，必须与 router.dart 里 branches 的顺序一致。
abstract final class AppTabs {
  static const home = 0;
  static const record = 1;
  static const library = 2;
  static const settings = 3;
}
