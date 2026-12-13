import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 调试浮层：显示识别到的条码框、变焦倍数、识别方向等。
///
/// 现在默认**开启**。原因：识别能力受机型、光线、面单距离影响很大，
/// 出问题时用户只能描述“认不出来”，没法说清卡在哪一步。
/// 把中间状态直接画在屏幕上，截图就能定位。
/// 正式发版前可以把它改回 false，或在设置里关掉。
class DebugOverlayNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle(bool enabled) => state = enabled;
}

final debugOverlayProvider =
    NotifierProvider<DebugOverlayNotifier, bool>(DebugOverlayNotifier.new);
