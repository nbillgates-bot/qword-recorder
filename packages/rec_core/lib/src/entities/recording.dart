import '../sync/sync_meta.dart';
import 'storage_location.dart';

enum RecordingKind {
  /// 发货：录打包封箱。
  shipment,

  /// 退货：录拆包验货。
  returnInspection,
}

/// 一段录像的元数据。视频文件本身不在这里，只记录位置和指纹。
final class Recording {
  const Recording({
    required this.meta,
    required this.trackingNo,
    required this.kind,
    required this.startedAt,
    required this.endedAt,
    required this.operatorId,
    this.orderNo,
    this.linkedRecordingId,
    this.stationId,
    this.sizeBytes = 0,
    this.segmentHashes = const [],
    this.weightGrams,
    this.tags = const {},
    this.locations = const [],
  });

  final SyncMeta meta;

  /// 已规范化的物流单号（见 normalizeTrackingNo）。
  final String trackingNo;
  final RecordingKind kind;
  final DateTime startedAt;
  final DateTime endedAt;
  final String operatorId;
  final String? orderNo;

  /// 退货录像关联的原发货录像，用于对比播放。
  final String? linkedRecordingId;
  final String? stationId;
  final int sizeBytes;

  /// 每个分段文件的 SHA-256，按顺序排列，用于证明视频未被改动。
  final List<String> segmentHashes;

  /// 电子秤读数（克）。
  final int? weightGrams;
  final Set<String> tags;
  final List<StorageLocation> locations;

  String get id => meta.id;

  Duration get duration => endedAt.difference(startedAt);

  bool get isDisputed => tags.contains(RecordingTags.disputed);

  /// 至少有一个本机以外的已校验备份，才允许清理本机文件。
  bool get isSafelyBackedUp => locations.any(
        (l) => l.kind != StorageKind.device && l.verifiedAt != null,
      );

  Recording copyWith({
    SyncMeta? meta,
    String? trackingNo,
    RecordingKind? kind,
    DateTime? startedAt,
    DateTime? endedAt,
    String? operatorId,
    String? orderNo,
    String? linkedRecordingId,
    String? stationId,
    int? sizeBytes,
    List<String>? segmentHashes,
    int? weightGrams,
    Set<String>? tags,
    List<StorageLocation>? locations,
  }) =>
      Recording(
        meta: meta ?? this.meta,
        trackingNo: trackingNo ?? this.trackingNo,
        kind: kind ?? this.kind,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt ?? this.endedAt,
        operatorId: operatorId ?? this.operatorId,
        orderNo: orderNo ?? this.orderNo,
        linkedRecordingId: linkedRecordingId ?? this.linkedRecordingId,
        stationId: stationId ?? this.stationId,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        segmentHashes: segmentHashes ?? this.segmentHashes,
        weightGrams: weightGrams ?? this.weightGrams,
        tags: tags ?? this.tags,
        locations: locations ?? this.locations,
      );
}

/// 系统内置标签。
abstract final class RecordingTags {
  static const disputed = 'disputed';
}
