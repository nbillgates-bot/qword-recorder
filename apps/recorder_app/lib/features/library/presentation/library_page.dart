import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../l10n/strings_ext.dart';
import '../../../shared/async_value_view.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_tile.dart';
import '../application/library_providers.dart';

/// 证据库：按单号、类型、是否纠纷检索录像。
/// 首页的“查证据 / 扫码查找”会带上 initialKeyword 或 autofocusSearch 进入。
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({
    super.key,
    this.initialKeyword,
    this.autofocusSearch = false,
  });

  /// 从首页搜索框带过来的关键词，进入即可看到结果。
  final String? initialKeyword;

  /// 从首页“扫码查找”进入时为 true，键盘直接弹出。
  final bool autofocusSearch;

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  late final _searchController = TextEditingController(
    text: widget.initialKeyword ?? '',
  );
  late final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    final keyword = widget.initialKeyword;
    if (keyword != null && keyword.isNotEmpty) {
      // 首页带了关键词进来：直接作为筛选条件，不用再输一遍。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(libraryFilterProvider.notifier).setKeyword(keyword);
        }
      });
    }
    if (widget.autofocusSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final filter = ref.watch(libraryFilterProvider);
    final notifier = ref.read(libraryFilterProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(s.navLibrary)),
      body: RecPageBody(
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.sm),
            RecSearchField(
              hint: s.searchHint,
              controller: _searchController,
              focusNode: _focusNode,
              autofocus: widget.autofocusSearch,
              onChanged: notifier.setKeyword,
            ),
            const SizedBox(height: AppSpacing.md),
            RecSegmented<RecordingKind?>(
              segments: [
                RecSegment(value: null, label: s.filterAll),
                for (final k in RecordingKind.values)
                  RecSegment(
                    value: k,
                    label: k.label(s),
                    icon: k.icon,
                    tone: k.tone,
                  ),
              ],
              value: filter.kind,
              onChanged: notifier.setKind,
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: Text(s.onlyDisputed),
                selected: filter.onlyDisputed,
                onSelected: notifier.setOnlyDisputed,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: _LibraryResults(isFiltered: !filter.isEmpty)),
          ],
        ),
      ),
    );
  }
}

class _LibraryResults extends ConsumerWidget {
  const _LibraryResults({required this.isFiltered});

  final bool isFiltered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    return AsyncValueView(
      value: ref.watch(libraryResultsProvider),
      onRetry: () => ref.invalidate(libraryResultsProvider),
      data: (list) {
        if (list.isEmpty) {
          return RecEmptyState(
            icon: isFiltered
                ? Icons.search_off_rounded
                : Icons.video_library_outlined,
            title: isFiltered ? s.noResultTitle : s.emptyLibraryTitle,
            message: isFiltered ? s.noResultMessage : s.emptyLibraryMessage,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          itemCount: list.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (_, i) => RecordingTile(recording: list[i]),
        );
      },
    );
  }
}
