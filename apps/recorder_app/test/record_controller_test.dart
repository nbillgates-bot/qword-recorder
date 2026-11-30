import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_data/rec_data.dart';
import 'package:rec_recorder/rec_recorder.dart';
import 'package:recorder_app/app/providers.dart';
import 'package:recorder_app/features/record/application/record_controller.dart';
import 'package:recorder_app/shared/recording_settings.dart';

const _no = 'SF1234567890';

/// 在虚拟时间里运行：容器、计时器、流订阅都必须在 fakeAsync 区域内创建。
void _run(void Function(FakeAsync async, ProviderContainer c) body) {
  fakeAsync((async) {
    final c = ProviderContainer(
      overrides: [
        recorderProvider.overrideWithValue(FakeRecorder()),
        // 打包员名字与水印读取数据库，这里给内存库，测试不碰磁盘。
        databaseProvider.overrideWithValue(AppDatabase.memory()),
        // 用内存仓库隔离数据库，控制器测试只关心流程本身。
        recordingRepositoryProvider.overrideWith((ref) {
          final repo = InMemoryRecordingRepository(
            deviceId: 'test-device',
            clock: ref.watch(clockProvider),
          );
          ref.onDispose(repo.dispose);
          return repo;
        }),
      ],
    );
    c.read(recordingSettingsProvider.notifier).setIdleTimeout(1);
    c.read(recordControllerProvider);
    async.flushMicrotasks();
    body(async, c);
    c.dispose();
    async.flushMicrotasks();
  });
}

void _scan(FakeAsync async, ProviderContainer c, String raw) {
  c.read(recordControllerProvider.notifier).submitManual(raw);
  async.flushMicrotasks();
}

RecordSessionState _state(ProviderContainer c) =>
    c.read(recordControllerProvider);

void main() {
  test('无操作超时后自动结束并保存', () {
    _run((async, c) {
      _scan(async, c, _no);
      expect(_state(c).isRecording, isTrue);

      async.elapse(const Duration(minutes: 1, seconds: 1));
      async.flushMicrotasks();

      expect(_state(c).isRecording, isFalse);
      expect(_state(c).saved.single.trackingNo, _no);
      expect(_state(c).notice?.type, RecordNoticeType.autoStopped);
    });
  });

  test('同一单号重复识别会重新计时', () {
    _run((async, c) {
      _scan(async, c, _no);
      async.elapse(const Duration(seconds: 50));
      _scan(async, c, _no);

      async.elapse(const Duration(seconds: 30));
      async.flushMicrotasks();
      expect(_state(c).isRecording, isTrue, reason: '重新计时后还没到 1 分钟');
      expect(_state(c).saved, isEmpty);

      async.elapse(const Duration(seconds: 35));
      async.flushMicrotasks();
      expect(_state(c).isRecording, isFalse);
      expect(_state(c).saved, hasLength(1));
    });
  });

  test('手动结束后计时取消，不会再触发', () {
    _run((async, c) {
      _scan(async, c, _no);
      c.read(recordControllerProvider.notifier).stop();
      async.flushMicrotasks();
      expect(_state(c).notice?.type, RecordNoticeType.saved);

      async.elapse(const Duration(minutes: 5));
      async.flushMicrotasks();
      expect(_state(c).saved, hasLength(1));
      expect(_state(c).notice?.type, RecordNoticeType.saved);
    });
  });
}
