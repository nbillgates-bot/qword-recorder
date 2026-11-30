import 'dart:async';

import '../entities/recording.dart';
import '../result/result.dart';
import '../sync/sync_meta.dart';
import 'recording_query.dart';
import 'recording_repository.dart';

/// 内存实现：用于单元测试、UI 开发和演示数据。行为语义与 SQLite 实现一致。
class InMemoryRecordingRepository implements RecordingRepository {
  InMemoryRecordingRepository({
    required this.deviceId,
    Clock? clock,
    Iterable<Recording> seed = const [],
  }) : _clock = clock ?? DateTime.now {
    for (final r in seed) {
      _items[r.id] = r;
    }
  }

  final String deviceId;
  final Clock _clock;
  final Map<String, Recording> _items = {};
  final StreamController<void> _changes = StreamController.broadcast();

  @override
  Future<Result<Recording>> save(Recording recording) async {
    final existing = _items[recording.id];
    final saved = existing == null
        ? recording
        : recording.copyWith(
            meta: existing.meta.touch(deviceId: deviceId, now: _clock()),
          );
    _items[saved.id] = saved;
    _changes.add(null);
    return Ok(saved);
  }

  @override
  Future<Result<Recording>> getById(String id) async {
    final r = _items[id];
    if (r == null || r.meta.isDeleted) {
      return Err(AppFailure(FailureCode.notFound, 'recording $id'));
    }
    return Ok(r);
  }

  @override
  Future<Result<List<Recording>>> findByTrackingNo(String trackingNo) =>
      search(RecordingQuery(keyword: trackingNo, limit: 1 << 30))
          .then((res) => res.map(
                (list) => list.where((r) => r.trackingNo == trackingNo).toList(),
              ));

  @override
  Future<Result<List<Recording>>> search(RecordingQuery query) async {
    final list = _items.values.where(query.matches).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return Ok(list.skip(query.offset).take(query.limit).toList());
  }

  @override
  Future<Result<void>> delete(String id) async {
    final r = _items[id];
    if (r == null) return Err(AppFailure(FailureCode.notFound, 'recording $id'));
    _items[id] = r.copyWith(
      meta: r.meta.markDeleted(deviceId: deviceId, now: _clock()),
    );
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Stream<void> watchChanges() => _changes.stream;

  Future<void> dispose() => _changes.close();
}
