import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';

import '../../../app/providers.dart';
import '../../../shared/result_x.dart';

/// 证据库的筛选条件（界面状态，不是查询对象；查询由 SearchRecordings 生成）。
final class LibraryFilter {
  const LibraryFilter({this.keyword = '', this.kind, this.onlyDisputed = false});

  final String keyword;
  final RecordingKind? kind;
  final bool onlyDisputed;

  bool get isEmpty => keyword.trim().isEmpty && kind == null && !onlyDisputed;
}

class LibraryFilterNotifier extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => const LibraryFilter();

  void setKeyword(String value) => state = LibraryFilter(
        keyword: value,
        kind: state.kind,
        onlyDisputed: state.onlyDisputed,
      );

  void setKind(RecordingKind? value) => state = LibraryFilter(
        keyword: state.keyword,
        kind: value,
        onlyDisputed: state.onlyDisputed,
      );

  void setOnlyDisputed(bool value) => state = LibraryFilter(
        keyword: state.keyword,
        kind: state.kind,
        onlyDisputed: value,
      );
}

final libraryFilterProvider =
    NotifierProvider<LibraryFilterNotifier, LibraryFilter>(
  LibraryFilterNotifier.new,
);

final libraryResultsProvider = FutureProvider<List<Recording>>((ref) async {
  ref.watch(recordingChangesProvider);
  final f = ref.watch(libraryFilterProvider);
  final result = await ref.watch(searchRecordingsProvider).call(
        rawKeyword: f.keyword,
        kind: f.kind,
        onlyDisputed: f.onlyDisputed,
        limit: 200,
      );
  return result.unwrapOrThrow();
});
