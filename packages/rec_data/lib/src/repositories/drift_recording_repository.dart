import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rec_core/rec_core.dart';

import '../db/database.dart';
import '../db/mappers.dart';

/// SQLite 实现的录像仓库。
///
/// 语义必须与 `InMemoryRecordingRepository` 完全一致（见 RecordingQuery.matches），
/// 两边的单元测试用同一组用例，保证替换实现时行为不变。
class DriftRecordingRepository implements RecordingRepository {
  DriftRecordingRepository(
    this._db, {
    required this.deviceId,
    Clock? clock,
    this.documentsPath = '',
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final String deviceId;
  final Clock _clock;

  /// 本机 Documents 目录。读出来的录像文件位置会按它重新拼，
  /// 兼容老版本存下的、因容器 UUID 变化而失效的绝对路径。
  final String documentsPath;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<Result<Recording>> save(Recording recording) async {
    try {
      final existing = await (_db.select(_db.recordingRows)
            ..where((t) => t.id.equals(recording.id)))
          .getSingleOrNull();
      final toSave = existing == null
          ? recording
          : recording.copyWith(
              meta: existing.toEntity().meta.touch(
                    deviceId: deviceId,
                    now: _clock(),
                  ),
            );
      await _db.into(_db.recordingRows).insertOnConflictUpdate(toSave.toCompanion());
      _changes.add(null);
      return Ok(toSave);
    } on Object catch (e) {
      return Err(AppFailure(FailureCode.io, 'save failed', e));
    }
  }

  /// 行 → 实体，顺带把文件位置归一化成相对路径。
  ///
  /// 老版本存的是绝对路径。iOS 每次更新 App 都会换容器 UUID，那些路径
  /// 全部失效——录像文件其实还在，只是指向它的线断了，用户看到的就是
  /// "更新一次程序，之前保存的录像就没了"。这里读到旧数据时顺手修，
  /// 下次保存就会写回相对形式。
  Recording _entity(RecordingRow row) {
    final r = row.toEntity();
    if (documentsPath.isEmpty) return r;
    return r.copyWith(
      locations: [
        for (final l in r.locations)
          l.kind == StorageKind.device
              ? StorageLocation(
                  kind: l.kind,
                  uri: normalizeStoredPath(l.uri),
                  holderDeviceId: l.holderDeviceId,
                  verifiedAt: l.verifiedAt,
                )
              : l,
      ],
    );
  }

  @override
  Future<Result<Recording>> getById(String id) async {
    try {
      final row = await (_db.select(_db.recordingRows)
            ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (row == null) {
        return Err(AppFailure(FailureCode.notFound, 'recording $id'));
      }
      return Ok(_entity(row));
    } on Object catch (e) {
      return Err(AppFailure(FailureCode.io, 'get failed', e));
    }
  }

  @override
  Future<Result<List<Recording>>> findByTrackingNo(String trackingNo) async {
    try {
      final rows = await (_db.select(_db.recordingRows)
            ..where(
              (t) => t.trackingNo.equals(trackingNo) & t.deletedAt.isNull(),
            )
            ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
          .get();
      return Ok(rows.map(_entity).toList());
    } on Object catch (e) {
      return Err(AppFailure(FailureCode.io, 'find failed', e));
    }
  }

  @override
  Future<Result<List<Recording>>> search(RecordingQuery query) async {
    try {
      final q = _db.select(_db.recordingRows)..where((t) => t.deletedAt.isNull());

      final keyword = query.keyword;
      if (keyword != null && keyword.isNotEmpty) {
        // 模糊匹配：直接包含即可，与内存实现保持一致。
        q.where(
          (t) => t.trackingNo.contains(keyword) | t.orderNo.contains(keyword),
        );
      }
      if (query.kind != null) {
        q.where((t) => t.kind.equals(query.kind!.name));
      }
      if (query.from != null) {
        q.where((t) => t.startedAt.isBiggerOrEqualValue(_micros(query.from!)));
      }
      if (query.to != null) {
        q.where((t) => t.startedAt.isSmallerThanValue(_micros(query.to!)));
      }
      if (query.operatorId != null) {
        q.where((t) => t.operatorId.equals(query.operatorId!));
      }
      if (query.onlyDisputed) {
        // tags 存 JSON 文本；纠纷标签用 LIKE 粗筛，命中后再精确校验。
        q.where((t) => t.tags.contains(RecordingTags.disputed));
      }
      q
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
        ..limit(query.limit, offset: query.offset);

      final rows = await q.get();
      final result = rows.map(_entity).toList();
      // LIKE 只是粗筛，这里用实体逻辑做最终判定。
      return Ok(result.where(query.matches).toList());
    } on Object catch (e) {
      return Err(AppFailure(FailureCode.io, 'search failed', e));
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    try {
      final row = await (_db.select(_db.recordingRows)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (row == null) {
        return Err(AppFailure(FailureCode.notFound, 'recording $id'));
      }
      final deleted = row.toEntity().copyWith(
            meta: row.toEntity().meta.markDeleted(
                  deviceId: deviceId,
                  now: _clock(),
                ),
          );
      await _db
          .into(_db.recordingRows)
          .insertOnConflictUpdate(deleted.toCompanion());
      _changes.add(null);
      return const Ok(null);
    } on Object catch (e) {
      return Err(AppFailure(FailureCode.io, 'delete failed', e));
    }
  }

  @override
  Stream<void> watchChanges() => _changes.stream;

  Future<void> dispose() => _changes.close();

  int _micros(DateTime t) => t.toUtc().microsecondsSinceEpoch;
}
