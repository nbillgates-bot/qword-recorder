import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_data/rec_data.dart';

void main() {
  late AppDatabase db;
  late DriftRecordingRepository repo;
  final now = DateTime.utc(2026, 11, 28, 10);
  DateTime clock() => now;

  Recording make(
    String no,
    RecordingKind kind, {
    int minutesAgo = 0,
    Set<String> tags = const {},
    List<StorageLocation> locations = const [],
  }) {
    final start = now.subtract(Duration(minutes: minutesAgo));
    return Recording(
      meta: SyncMeta.create(deviceId: 'd1', clock: clock),
      trackingNo: no,
      kind: kind,
      startedAt: start,
      endedAt: start.add(const Duration(seconds: 60)),
      operatorId: 'op1',
      sizeBytes: 1000,
      segmentHashes: const ['abc'],
      tags: tags,
      locations: locations,
    );
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftRecordingRepository(db, deviceId: 'd1', clock: clock);
  });

  tearDown(() async {
    await repo.dispose();
    await db.close();
  });

  test('保存后能读回，字段完整', () async {
    final saved = (await repo.save(make('SF100', RecordingKind.shipment))).valueOrNull!;
    final loaded = (await repo.getById(saved.id)).valueOrNull!;

    expect(loaded.trackingNo, 'SF100');
    expect(loaded.kind, RecordingKind.shipment);
    expect(loaded.sizeBytes, 1000);
    expect(loaded.segmentHashes, ['abc']);
    expect(loaded.startedAt, saved.startedAt);
    expect(loaded.meta.deviceId, 'd1');
  });

  test('多个存储位置与标签能往返', () async {
    final r = make(
      'SF200',
      RecordingKind.returnInspection,
      tags: {RecordingTags.disputed},
      locations: [
        const StorageLocation(kind: StorageKind.device, uri: '/a.mp4'),
        StorageLocation(
          kind: StorageKind.lanHost,
          uri: 'lan://mac/a.mp4',
          verifiedAt: now,
        ),
      ],
    );
    final saved = (await repo.save(r)).valueOrNull!;
    final loaded = (await repo.getById(saved.id)).valueOrNull!;

    expect(loaded.tags, contains(RecordingTags.disputed));
    expect(loaded.locations, hasLength(2));
    expect(loaded.isSafelyBackedUp, isTrue, reason: '有已校验的局域网备份');
  });

  test('搜索：单号模糊匹配，按时间倒序', () async {
    await repo.save(make('SF100', RecordingKind.shipment, minutesAgo: 30));
    await repo.save(make('SF100', RecordingKind.returnInspection, minutesAgo: 10));
    await repo.save(make('YT200', RecordingKind.shipment, minutesAgo: 20));

    final list = (await repo.search(const RecordingQuery(keyword: 'SF1'))).valueOrNull!;
    expect(list, hasLength(2));
    expect(list.first.kind, RecordingKind.returnInspection, reason: '最新的在前');
  });

  test('搜索：按类型、时间区间、纠纷过滤', () async {
    await repo.save(make('SF100', RecordingKind.shipment, minutesAgo: 30));
    await repo.save(make(
      'SF101',
      RecordingKind.returnInspection,
      minutesAgo: 10,
      tags: {RecordingTags.disputed},
    ));

    final returns =
        (await repo.search(const RecordingQuery(kind: RecordingKind.returnInspection)))
            .valueOrNull!;
    expect(returns.map((r) => r.trackingNo), ['SF101']);

    final disputed =
        (await repo.search(const RecordingQuery(onlyDisputed: true))).valueOrNull!;
    expect(disputed.map((r) => r.trackingNo), ['SF101']);

    final window = (await repo.search(RecordingQuery(
      from: now.subtract(const Duration(minutes: 20)),
      to: now,
    )))
        .valueOrNull!;
    expect(window.map((r) => r.trackingNo), ['SF101']);
  });

  test('软删除后查不到，但记录仍保留在库里', () async {
    final saved = (await repo.save(make('YT200', RecordingKind.shipment))).valueOrNull!;
    await repo.delete(saved.id);

    expect((await repo.getById(saved.id)).isOk, isFalse);
    final rows = await db.select(db.recordingRows).get();
    expect(rows, hasLength(1), reason: '软删除不物理删除');
    expect(rows.single.deletedAt, isNotNull);
  });

  test('重复保存会递增版本并更新时间', () async {
    final saved = (await repo.save(make('SF300', RecordingKind.shipment))).valueOrNull!;
    final again = (await repo.save(saved.copyWith(sizeBytes: 2000))).valueOrNull!;

    expect(again.meta.version, saved.meta.version + 1);
    expect(again.sizeBytes, 2000);
  });

  test('设置键值可读写', () async {
    await db.writeSetting('operatorName', '小李');
    expect(await db.readSetting('operatorName'), '小李');
    await db.writeSetting('operatorName', '小王');
    expect(await db.readSetting('operatorName'), '小王');
    expect(await db.readSetting('missing'), isNull);
  });
}
