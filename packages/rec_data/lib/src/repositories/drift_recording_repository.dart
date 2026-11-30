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
  DriftRecordingRepository(this._db, {required this.deviceId, Clock? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final String deviceId;
  final Clock _clock;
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

  @override
  Future<Result<Recording>> getById(String id) async {
    try {
      final row = await (_db.select(_db.recordingRows)
            ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (row == null) {
        return Err(AppFailure(FailureCode.notFound, 'recording $id'));
      }
      return Ok(row.toEntity());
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
      return Ok(rows.map((r) => r.toEntity()).toList());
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
      final result = rows.map((r) => r.toEntity()).toList();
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
