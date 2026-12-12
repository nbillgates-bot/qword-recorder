import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../l10n/strings_ext.dart';
import '../../../shared/async_value_view.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_tile.dart';
import '../application/library_providers.dart';

/// 证据库顶部的分类：全部 / 发货 / 退货 / 纠纷。
///
/// 用一个枚举表达四种组合，避免“类型筛选 + 纠纷开关”两个控件互相打架
/// （比如同时选了“发货”又开了“只看纠纷”再关掉类型，语义就模糊了）。
enum LibraryCategory {
  all,
  shipment,
  returnInspection,
  disputed;

  RecordingKind? get kind => switch (this) {
        LibraryCategory.shipment => RecordingKind.shipment,
        LibraryCategory.returnInspection => RecordingKind.returnInspection,
        _ => null,
      };

  bool get onlyDisputed => this == LibraryCategory.disputed;
}

/// 证据库：按单号检索，用顶部四个分类切换口径。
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

  LibraryCategory get _category {
    final f = ref.watch(libraryFilterProvider);
    if (f.onlyDisputed) return LibraryCategory.disputed;
    return switch (f.kind) {
      RecordingKind.shipment => LibraryCategory.shipment,
      RecordingKind.returnInspection => LibraryCategory.returnInspection,
      null => LibraryCategory.all,
    };
  }

  void _selectCategory(LibraryCategory category) {
    final n = ref.read(libraryFilterProvider.notifier);
    n.setKind(category.kind);
    n.setOnlyDisputed(category.onlyDisputed);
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
            RecSegmented<LibraryCategory>(
              segments: [
                for (final c in LibraryCategory.values)
                  RecSegment(
                    value: c,
                    label: switch (c) {
                      LibraryCategory.all => s.filterAll,
                      LibraryCategory.disputed => s.filterDisputedAll,
                      LibraryCategory.shipment => s.kindShipment,
                      LibraryCategory.returnInspection => s.kindReturn,
                    },
                    tone: c == LibraryCategory.disputed
                        ? RecTone.danger
                        : (c.kind?.tone ?? RecTone.brand),
                  ),
              ],
              value: _category,
              onChanged: _selectCategory,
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
