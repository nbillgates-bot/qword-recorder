import '../entities/recording.dart';
import '../result/result.dart';
import 'recording_query.dart';

/// 录像元数据仓库接口。上层只依赖它；实现在 rec_data（SQLite）
/// 或 InMemoryRecordingRepository（测试和 UI 开发）。
abstract interface class RecordingRepository {
  /// 新增或更新（按 id）。实现负责更新 SyncMeta。
  Future<Result<Recording>> save(Recording recording);

  Future<Result<Recording>> getById(String id);

  /// 按单号精确查找，最新的在前。一个单号可能有多段录像（发货 + 退货、重录）。
  Future<Result<List<Recording>>> findByTrackingNo(String trackingNo);

  /// 结果按 startedAt 倒序。
  Future<Result<List<Recording>>> search(RecordingQuery query);

  /// 软删除。
  Future<Result<void>> delete(String id);

  /// 数据变化通知，UI 据此刷新。
  Stream<void> watchChanges();
}
