import '../entities/recording.dart';

/// 录像检索条件。所有字段可选，组合为 AND。
/// 同一个对象同时用于本地 SQLite 查询和内存实现，保证两边语义一致。
final class RecordingQuery {
  const RecordingQuery({
    this.keyword,
    this.kind,
    this.from,
    this.to,
    this.operatorId,
    this.onlyDisputed = false,
    this.limit = 50,
    this.offset = 0,
  });

  /// 匹配单号或订单号（包含即可）。调用前应已规范化。
  final String? keyword;
  final RecordingKind? kind;

  /// 按 startedAt 过滤，区间 [from, to)。
  final DateTime? from;
  final DateTime? to;
  final String? operatorId;
  final bool onlyDisputed;
  final int limit;
  final int offset;

  /// 内存实现与测试共用的判定逻辑。SQL 实现必须与此保持一致。
  bool matches(Recording r) {
    if (r.meta.isDeleted) return false;
    final k = keyword;
    if (k != null && k.isNotEmpty) {
      final hit = r.trackingNo.contains(k) || (r.orderNo?.contains(k) ?? false);
      if (!hit) return false;
    }
    if (kind != null && r.kind != kind) return false;
    if (from != null && r.startedAt.isBefore(from!)) return false;
    if (to != null && !r.startedAt.isBefore(to!)) return false;
    if (operatorId != null && r.operatorId != operatorId) return false;
    if (onlyDisputed && !r.isDisputed) return false;
    return true;
  }
}
