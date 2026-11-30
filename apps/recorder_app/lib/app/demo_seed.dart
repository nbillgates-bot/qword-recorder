import 'dart:math';

import 'package:rec_core/rec_core.dart';

final _random = Random();

/// 模拟扫码用的随机单号（SF + 13 位数字）。
String randomDemoTrackingNo() =>
    'SF${List.generate(13, (_) => _random.nextInt(10)).join()}';

/// 演示数据：在接入真实数据库前，让 UI 有内容可看。只在开发环境使用。
List<Recording> buildDemoRecordings({required DateTime now, required String deviceId}) {
  const samples = [
    ('SF1458823190021', RecordingKind.shipment, 8, 62, <String>{}),
    ('YT7710293845512', RecordingKind.shipment, 25, 48, <String>{}),
    ('SF1458823190021', RecordingKind.returnInspection, 40, 95, {RecordingTags.disputed}),
    ('JT0098123377410', RecordingKind.shipment, 70, 55, <String>{}),
    ('ZTO78012239981', RecordingKind.shipment, 130, 71, <String>{}),
    ('YD4312098871', RecordingKind.returnInspection, 1500, 120, <String>{}),
    ('SF1302948811230', RecordingKind.shipment, 1560, 44, <String>{}),
  ];
  return [
    for (final (no, kind, minutesAgo, seconds, tags) in samples)
      () {
        final start = now.subtract(Duration(minutes: minutesAgo)).toUtc();
        return Recording(
          meta: SyncMeta.create(deviceId: deviceId, clock: () => start),
          trackingNo: no,
          kind: kind,
          startedAt: start,
          endedAt: start.add(Duration(seconds: seconds)),
          operatorId: 'demo-operator',
          sizeBytes: seconds * 600 * 1024,
          segmentHashes: ['demo-$no-$minutesAgo'],
          tags: tags,
          locations: [
            const StorageLocation(kind: StorageKind.device, uri: 'demo://local'),
          ],
        );
      }(),
  ];
}
