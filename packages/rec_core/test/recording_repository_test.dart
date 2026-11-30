import 'package:rec_core/rec_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 27, 10);
  DateTime clock() => now;

  Recording make(String no, RecordingKind kind, {int minutesAgo = 0, Set<String> tags = const {}}) {
    final start = now.subtract(Duration(minutes: minutesAgo));
    return Recording(
      meta: SyncMeta.create(deviceId: 'd1', clock: clock),
      trackingNo: no,
      kind: kind,
      startedAt: start,
      endedAt: start.add(const Duration(seconds: 60)),
      operatorId: 'op1',
      sizeBytes: 1000,
      tags: tags,
    );
  }

  late InMemoryRecordingRepository repo;

  setUp(() {
    repo = InMemoryRecordingRepository(deviceId: 'd1', clock: clock, seed: [
      make('SF100', RecordingKind.shipment, minutesAgo: 30),
      make('SF100', RecordingKind.returnInspection, minutesAgo: 10, tags: {RecordingTags.disputed}),
      make('YT200', RecordingKind.shipment, minutesAgo: 20),
    ]);
  });

  test('按单号查找，最新在前', () async {
    final list = (await repo.findByTrackingNo('SF100')).valueOrNull!;
    expect(list.map((r) => r.kind), [RecordingKind.returnInspection, RecordingKind.shipment]);
  });

  test('检索用例会规范化输入', () async {
    final list = (await SearchRecordings(repo)(rawKeyword: ' yt-200 ')).valueOrNull!;
    expect(list.single.trackingNo, 'YT200');
  });

  test('软删除后查不到', () async {
    final id = (await repo.findByTrackingNo('YT200')).valueOrNull!.single.id;
    await repo.delete(id);
    expect((await repo.getById(id)).isOk, isFalse);
  });

  test('首页统计', () async {
    final stats = (await GetDashboardStats(repo, clock: clock)()).valueOrNull!;
    expect(stats.todayShipments, 2);
    expect(stats.todayReturns, 1);
    expect(stats.todayBytes, 3000);
    expect(stats.disputedCount, 1);
  });

  test('LWW 冲突决胜', () {
    final a = SyncMeta(id: 'x', deviceId: 'a', createdAt: now, updatedAt: now);
    final b = SyncMeta(id: 'x', deviceId: 'b', createdAt: now, updatedAt: now);
    expect(b.isNewerThan(a), isTrue);
    expect(a.isNewerThan(b), isFalse);
  });
}
