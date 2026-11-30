import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 调试浮层：显示识别到的条码框和当前变焦倍数。
/// 只用于验证自动识别与自动放大，默认关闭。
class DebugOverlayNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle(bool enabled) => state = enabled;
}

final debugOverlayProvider =
    NotifierProvider<DebugOverlayNotifier, bool>(DebugOverlayNotifier.new);
