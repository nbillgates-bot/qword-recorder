import 'package:uuid/uuid.dart';

/// 当前时间来源。注入它而不是直接调用 DateTime.now()，测试才能固定时间。
typedef Clock = DateTime Function();

/// 生成实体 ID。用 UUID v7：按时间有序，多设备离线生成也不会冲突。
class IdGenerator {
  const IdGenerator();

  static const Uuid _uuid = Uuid();

  String next() => _uuid.v7();
}

/// 所有可同步实体共有的字段。
///
/// 实体通过组合持有它而不是继承，同步引擎因此可以统一处理任何实体。
final class SyncMeta {
  const SyncMeta({
    required this.id,
    required this.deviceId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.version = 1,
  });

  factory SyncMeta.create({
    required String deviceId,
    required Clock clock,
    IdGenerator ids = const IdGenerator(),
  }) {
    final now = clock().toUtc();
    return SyncMeta(
      id: ids.next(),
      deviceId: deviceId,
      createdAt: now,
      updatedAt: now,
    );
  }

  final String id;

  /// 最后一次修改它的设备。
  final String deviceId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 软删除时间。删除也要同步到其他设备，所以不能物理删除。
  final DateTime? deletedAt;
  final int version;

  bool get isDeleted => deletedAt != null;

  /// 记录一次修改。
  SyncMeta touch({required String deviceId, required DateTime now}) => SyncMeta(
        id: id,
        deviceId: deviceId,
        createdAt: createdAt,
        updatedAt: now.toUtc(),
        deletedAt: deletedAt,
        version: version + 1,
      );

  SyncMeta markDeleted({required String deviceId, required DateTime now}) {
    final utc = now.toUtc();
    return SyncMeta(
      id: id,
      deviceId: deviceId,
      createdAt: createdAt,
      updatedAt: utc,
      deletedAt: utc,
      version: version + 1,
    );
  }

  /// Last-Write-Wins：updatedAt 新的胜出；相同时按 deviceId 决胜，
  /// 保证所有设备对同一冲突得出相同结论。
  bool isNewerThan(SyncMeta other) {
    if (updatedAt != other.updatedAt) {
      return updatedAt.isAfter(other.updatedAt);
    }
    return deviceId.compareTo(other.deviceId) > 0;
  }

  @override
  bool operator ==(Object other) =>
      other is SyncMeta &&
      other.id == id &&
      other.deviceId == deviceId &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.deletedAt == deletedAt &&
      other.version == version;

  @override
  int get hashCode =>
      Object.hash(id, deviceId, createdAt, updatedAt, deletedAt, version);
}
