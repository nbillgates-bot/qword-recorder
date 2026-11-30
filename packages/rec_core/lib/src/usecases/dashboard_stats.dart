import '../entities/recording.dart';
import '../repositories/recording_query.dart';
import '../repositories/recording_repository.dart';
import '../result/result.dart';
import '../sync/sync_meta.dart';

/// 首页统计数据。
final class DashboardStats {
  const DashboardStats({
    required this.todayShipments,
    required this.todayReturns,
    required this.todayBytes,
    required this.disputedCount,
  });

  final int todayShipments;
  final int todayReturns;
  final int todayBytes;
  final int disputedCount;

  int get todayTotal => todayShipments + todayReturns;
}

/// 统计“今天”（按设备本地日期）的录制情况。
class GetDashboardStats {
  const GetDashboardStats(this._repo, {required Clock clock}) : _clock = clock;

  final RecordingRepository _repo;
  final Clock _clock;

  static const _all = 1 << 30;

  Future<Result<DashboardStats>> call() async {
    final now = _clock().toLocal();
    final start = DateTime(now.year, now.month, now.day);
    final today = await _repo.search(
      RecordingQuery(from: start.toUtc(), to: start.add(const Duration(days: 1)).toUtc(), limit: _all),
    );
    final disputed = await _repo.search(
      const RecordingQuery(onlyDisputed: true, limit: _all),
    );
    return switch ((today, disputed)) {
      (Ok(value: final t), Ok(value: final d)) => Ok(_build(t, d.length)),
      (Err(:final failure), _) || (_, Err(:final failure)) => Err(failure),
    };
  }

  DashboardStats _build(List<Recording> today, int disputed) => DashboardStats(
        todayShipments:
            today.where((r) => r.kind == RecordingKind.shipment).length,
        todayReturns:
            today.where((r) => r.kind == RecordingKind.returnInspection).length,
        todayBytes: today.fold(0, (sum, r) => sum + r.sizeBytes),
        disputedCount: disputed,
      );
}
