import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 调试浮层：显示识别到的条码框、变焦倍数、识别方向等。
///
/// 默认**关闭**。这些是排查识别问题用的内部状态，不是给最终用户看的内容，
/// 常驻在画面上会让人以为程序出了问题。调试时在设置里打开。
class DebugOverlayNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle(bool enabled) => state = enabled;
}

final debugOverlayProvider =
    NotifierProvider<DebugOverlayNotifier, bool>(DebugOverlayNotifier.new);
