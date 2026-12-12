import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 语音播报。录制时手机在支架上、人低着头打包，看屏幕不方便，
/// 所以关键事件（开始录、重复单号）用声音反馈。
///
/// 播报是“尽量完成”的：任何一步失败都只记日志，绝不让录制流程中断——
/// 声音没出来是小事，录制卡住是大事。
abstract interface class Speaker {
  Future<void> speak(String text);

  Future<void> dispose();
}

class TtsSpeaker implements Speaker {
  TtsSpeaker() {
    _init();
  }

  final _tts = FlutterTts();
  Future<void>? _ready;

  Future<void> _init() {
    _ready ??= () async {
      try {
        // 中文播报。单号尾号用数字读出来，中文语音引擎读数字比读英文更自然。
        await _tts.setLanguage('zh-CN');
        await _tts.setSpeechRate(0.5);
        await _tts.setVolume(1.0);
        await _tts.setPitch(1.0);
      } on Object catch (e) {
        debugPrint('TtsSpeaker init failed: $e');
      }
    }();
    return _ready!;
  }

  @override
  Future<void> speak(String text) async {
    if (text.isEmpty) return;
    try {
      await _init();
      // 打断上一条：连续识别到两张面单时，不能排队念旧单号。
      await _tts.stop();
      await _tts.speak(text);
    } on Object catch (e) {
      debugPrint('TtsSpeaker speak failed: $e');
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await _tts.stop();
    } on Object catch (_) {
      // 退出时播报引擎已经不可用，忽略即可。
    }
  }
}

/// 静音实现：测试和网页端用，避免依赖平台语音引擎。
class SilentSpeaker implements Speaker {
  const SilentSpeaker();

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> dispose() async {}
}

final speakerProvider = Provider<Speaker>((ref) {
  final speaker = TtsSpeaker();
  ref.onDispose(speaker.dispose);
  return speaker;
});
