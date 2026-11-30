import '../entities/recording.dart';
import '../repositories/recording_query.dart';
import '../repositories/recording_repository.dart';
import '../result/result.dart';
import '../utils/formatters.dart';

/// 证据库检索。负责把用户输入规范化后再查询，UI 不需要关心单号格式。
class SearchRecordings {
  const SearchRecordings(this._repo);

  final RecordingRepository _repo;

  Future<Result<List<Recording>>> call({
    String rawKeyword = '',
    RecordingKind? kind,
    DateTime? from,
    DateTime? to,
    bool onlyDisputed = false,
    int limit = 50,
    int offset = 0,
  }) {
    final keyword = normalizeTrackingNo(rawKeyword);
    return _repo.search(
      RecordingQuery(
        keyword: keyword.isEmpty ? null : keyword,
        kind: kind,
        from: from?.toUtc(),
        to: to?.toUtc(),
        onlyDisputed: onlyDisputed,
        limit: limit,
        offset: offset,
      ),
    );
  }
}
