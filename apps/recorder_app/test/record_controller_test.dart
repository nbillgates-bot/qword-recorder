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
const _no2 = 'YT7710293845512';

/// 在虚拟时间里运行：容器、计时器、流订阅都必须在 fakeAsync 区域内创建。
void _run(
  void Function(FakeAsync async, ProviderContainer c, FakeRecorder r) body,
) {
  fakeAsync((async) {
    final recorder = FakeRecorder();
    final c = ProviderContainer(
      overrides: [
        recorderProvider.overrideWithValue(recorder),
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
    body(async, c, recorder);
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
  test('进页面自动开录，不等扫码', () {
    _run((async, c, r) {
      expect(_state(c).isRecording, isTrue, reason: '一进页面就应该在录');
      expect(_state(c).phase, RecordPhase.awaitingCode);
      expect(_state(c).trackingNo, isNull);
    });
  });

  test('识别到单号后补进水印，不切段', () {
    _run((async, c, r) {
      _scan(async, c, _no);
      expect(_state(c).isRecording, isTrue);
      expect(_state(c).phase, RecordPhase.capturing);
      expect(_state(c).trackingNo, _no);
      expect(_state(c).saved, isEmpty, reason: '补单号不应该结束当前这段');
      expect(
        r.watermarkLines.any((l) => l.contains(_no)),
        isTrue,
        reason: '单号要写进正在录制的水印',
      );
      expect(_state(c).notice?.type, RecordNoticeType.bound);
    });
  });

  test('换一张面单自动切段：结束当前并开新的一段', () {
    _run((async, c, r) {
      _scan(async, c, _no);
      async.elapse(const Duration(seconds: 10));
      _scan(async, c, _no2);
      expect(_state(c).saved, hasLength(1));
      expect(_state(c).saved.single.trackingNo, _no);
      expect(_state(c).isRecording, isTrue);
      expect(_state(c).trackingNo, _no2);
    });
  });

  test('同一单号重复识别不切段', () {
    _run((async, c, r) {
      _scan(async, c, _no);
      async.elapse(const Duration(seconds: 3));
      _scan(async, c, _no);
      expect(_state(c).saved, isEmpty);
      expect(_state(c).isRecording, isTrue);
    });
  });

  test('无操作超时后自动结束并保存', () {
    _run((async, c, r) {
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
    _run((async, c, r) {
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
    _run((async, c, r) {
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
