import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../features/record/application/record_controller.dart';

/// 录制期间的防打扰。
///
/// 三件事：
/// 1. 屏幕不自动熄灭 —— 录制时用户双手在打包，不会去碰屏幕；
/// 2. 应用退到后台（来电、切走、锁屏）时立刻结束并保存当前这一段，
///    否则相机会被系统回收，文件停在半途变成坏文件；
/// 3. 回到前台后不自动续录，等用户重新扫码或进页面，避免误录。
///
/// 放在 App 根部而不是录制页里：录制页被切走时 widget 已经不在了，
/// 但它仍然需要感知前后台变化。
class RecordingGuard extends ConsumerStatefulWidget {
  const RecordingGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RecordingGuard> createState() => _RecordingGuardState();
}

class _RecordingGuardState extends ConsumerState<RecordingGuard>
    with WidgetsBindingObserver {
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releaseWakelock();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isRecording = ref.read(recordControllerProvider).isRecording;
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // 来电、切后台、锁屏都会走到这里。静默结束并保存，
        // 不要弹提示——用户这时候根本看不到屏幕。
        if (isRecording) {
          ref.read(recordControllerProvider.notifier).stopSilently();
        }
        _releaseWakelock();
      case AppLifecycleState.resumed:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// 录制状态变化时同步亮屏锁。
  void _syncWakelock(bool isRecording) {
    if (isRecording && !_holding) {
      _holding = true;
      // 失败不影响录制，只是屏幕可能息屏。
      unawaited(
        WakelockPlus.enable().catchError((Object _) {}),
      );
    } else if (!isRecording && _holding) {
      _releaseWakelock();
    }
  }

  void _releaseWakelock() {
    if (!_holding) return;
    _holding = false;
    unawaited(WakelockPlus.disable().catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) {
    // 亮屏锁跟着“录制页是否打开”走，而不是“是否在录”：
    // 用户停在录制页等面单时，也不会因为几分钟没操作就息屏黑掉。
    final onRecordTab = ref.watch(
      recordControllerProvider.select((s) => s.isOnRecordPage),
    );
    final isRecording = ref.watch(
      recordControllerProvider.select((s) => s.isRecording),
    );
    _syncWakelock(onRecordTab || isRecording);
    return widget.child;
  }
}
