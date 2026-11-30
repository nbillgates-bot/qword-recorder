import 'package:drift/drift.dart';
import 'package:rec_core/rec_core.dart';

import 'database.dart';
import 'json_codec.dart';

/// 实体 ↔ 数据库行 的映射。放在这里而不是仓库里，
/// 保证以后新增字段时只有一处需要改。
const _recordingKindToDb = {
  RecordingKind.shipment: 'shipment',
  RecordingKind.returnInspection: 'returnInspection',
};

RecordingKind _kindFromDb(String raw) => RecordingKind.values.firstWhere(
      (k) => k.name == raw,
      orElse: () => RecordingKind.shipment,
    );

/// 领域实体 → 表行。
extension RecordingToRow on Recording {
  RecordingRowsCompanion toCompanion() => RecordingRowsCompanion(
        id: Value(meta.id),
        trackingNo: Value(trackingNo),
        orderNo: Value(orderNo),
        kind: Value(_recordingKindToDb[kind] ?? 'shipment'),
        startedAt: Value(startedAt.millisecondsSinceEpoch * 1000),
        endedAt: Value(endedAt.millisecondsSinceEpoch * 1000),
        operatorId: Value(operatorId),
        stationId: Value(stationId),
        linkedRecordingId: Value(linkedRecordingId),
        sizeBytes: Value(sizeBytes),
        segmentHashes: Value(jsonEncodeStringList(segmentHashes)),
        weightGrams: Value(weightGrams),
        tags: Value(jsonEncodeStringList(tags.toList())),
        locations: Value(
          jsonEncodeStringList(
            locations.map(jsonEncodeStorageLocation).toList(),
          ),
        ),
        deviceId: Value(meta.deviceId),
        createdAt: Value(meta.createdAt.millisecondsSinceEpoch * 1000),
        updatedAt: Value(meta.updatedAt.millisecondsSinceEpoch * 1000),
        deletedAt: Value(meta.deletedAt?.millisecondsSinceEpoch == null
            ? null
            : meta.deletedAt!.millisecondsSinceEpoch * 1000),
        version: Value(meta.version),
      );
}

extension RecordingRowToEntity on RecordingRow {
  Recording toEntity() => Recording(
        meta: SyncMeta(
          id: id,
          deviceId: deviceId,
          createdAt: DateTime.fromMicrosecondsSinceEpoch(createdAt, isUtc: true),
          updatedAt: DateTime.fromMicrosecondsSinceEpoch(updatedAt, isUtc: true),
          deletedAt: deletedAt == null
              ? null
              : DateTime.fromMicrosecondsSinceEpoch(deletedAt!, isUtc: true),
          version: version,
        ),
        trackingNo: trackingNo,
        orderNo: orderNo,
        kind: _kindFromDb(kind),
        startedAt:
            DateTime.fromMicrosecondsSinceEpoch(startedAt, isUtc: true),
        endedAt: DateTime.fromMicrosecondsSinceEpoch(endedAt, isUtc: true),
        operatorId: operatorId,
        stationId: stationId,
        linkedRecordingId: linkedRecordingId,
        sizeBytes: sizeBytes,
        segmentHashes: jsonDecodeStringList(segmentHashes),
        weightGrams: weightGrams,
        tags: jsonDecodeStringList(tags).toSet(),
        locations: jsonDecodeStringList(locations)
            .map(jsonDecodeStorageLocation)
            .toList(),
      );
}
