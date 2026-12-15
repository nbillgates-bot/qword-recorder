import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../app/providers.dart';
import '../../../l10n/strings_ext.dart';
import '../../../shared/async_value_view.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_tile.dart';
import '../application/library_providers.dart';

/// 证据库顶部的分类：全部 / 发货 / 退货 / 纠纷。
///
/// 用一个枚举表达四种组合，避免“类型筛选 + 纠纷开关”两个控件互相打架。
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

/// 证据库：按单号检索，用顶部四个分类切换口径；单条左右滑动可标记或删除。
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
    _applyKeyword(widget.initialKeyword);
    if (widget.autofocusSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  /// 首页再次搜索时，路由复用同一个 LibraryPage，initState 不会再跑。
  /// 不在这里同步的话，第二次搜索的词就进不来（只有第一次有效）。
  @override
  void didUpdateWidget(LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialKeyword != widget.initialKeyword) {
      _applyKeyword(widget.initialKeyword);
      // 搜索框里的文字也要跟着换，否则显示的仍是上一次的词。
      _searchController.text = widget.initialKeyword ?? '';
    }
    if (widget.autofocusSearch && !oldWidget.autofocusSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  /// 首页带过来的关键词直接落成筛选条件，进入即可看到结果。
  void _applyKeyword(String? keyword) {
    if (keyword == null || keyword.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(libraryFilterProvider.notifier).setKeyword(keyword);
      }
    });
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
          itemBuilder: (_, i) => _SwipeableRow(recording: list[i]),
        );
      },
    );
  }
}

/// 单条录像的滑动操作。
///
/// 左滑只露出两个按钮，点了才执行：标记纠纷 / 删除。
/// 不能在滑到位时直接触发——那样误触一次就把录像删了。
///
/// 删除是两步：第一次点只把按钮改成「确认删除」，再点一次才真删。
/// 不用弹窗是刻意的——弹窗会盖住列表、要多一次点击，而且滑动手势
/// 和弹窗叠在一起时手指位置会跳。
class _SwipeableRow extends ConsumerStatefulWidget {
  const _SwipeableRow({required this.recording});

  final Recording recording;

  @override
  ConsumerState<_SwipeableRow> createState() => _SwipeableRowState();
}

class _SwipeableRowState extends ConsumerState<_SwipeableRow> {
  /// 已经点过一次删除，按钮处于「确认删除」态。
  bool _armed = false;

  Recording get recording => widget.recording;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final isDisputed = recording.isDisputed;

    return Slidable(
      key: ValueKey(recording.id),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.5,
        children: [
          SlidableAction(
            onPressed: (_) => _toggleDisputed(context),
            backgroundColor: isDisputed ? c.textSecondary : c.warning,
            foregroundColor: c.onBrand,
            icon: isDisputed
                ? Icons.report_off_outlined
                : Icons.report_outlined,
            label: isDisputed ? s.videoUnmarkDisputed : s.videoMarkDisputed,
          ),
          SlidableAction(
            // autoClose 必须关掉：默认 true 时点一下就收起面板，
            // 于是第一次点"删除"只是把面板关掉、按钮根本来不及变成
            // 「确认删除」，看起来就是"点一次就删了"或者"点了没反应"。
            // 关掉后第一次点击停在那，按钮切换成确认态，第二次才真删。
            autoClose: false,
            onPressed: (_) => _tapDelete(),
            backgroundColor: _armed ? c.danger : c.surfaceMuted,
            foregroundColor: _armed ? c.onBrand : c.textPrimary,
            icon: _armed
                ? Icons.delete_forever_rounded
                : Icons.delete_outline_rounded,
            label: _armed ? s.videoConfirmDelete : s.videoDelete,
          ),
        ],
      ),
      child: ColoredBox(
        color: c.background,
        child: RecordingTile(recording: recording),
      ),
    );
  }

  Future<void> _toggleDisputed(BuildContext context) async {
    final s = context.s;
    final tags = {...recording.tags};
    final wasDisputed = tags.contains(RecordingTags.disputed);
    wasDisputed
        ? tags.remove(RecordingTags.disputed)
        : tags.add(RecordingTags.disputed);
    final updated = recording.copyWith(
      tags: tags,
      meta: recording.meta.touch(
        deviceId: recording.meta.deviceId,
        now: DateTime.now(),
      ),
    );
    final result = await ref.read(recordingRepositoryProvider).save(updated);
    if (!context.mounted) return;
    // 成功与失败各回各自的提示，别写反。
    _toast(
      context,
      result.isOk
          ? (wasDisputed ? s.videoUnmarkedDisputed : s.videoMarkedDisputed)
          : s.videoSaveFailed,
    );
  }

  /// 第一次点：只把按钮切成「确认删除」，不动数据。
  /// 第二次点：真的删。任何一次滑动收起都会由外层重建复位。
  Future<void> _tapDelete() async {
    if (!_armed) {
      setState(() => _armed = true);
      return;
    }
    setState(() => _armed = false);
    await _delete(context, ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final s = context.s;
    // 先删文件再删记录：文件删不掉时保留记录，用户还能再试。
    final docs = ref.read(documentsPathProvider);
    for (final l in recording.locations) {
      if (l.kind != StorageKind.device || l.uri.isEmpty) continue;
      final file = File(resolveMediaPath(l.uri, docs));
      if (await file.exists()) {
        try {
          await file.delete();
        } on Object {
          if (!context.mounted) return;
          _toast(context, s.videoSaveFailed);
          return;
        }
      }
    }
    final result = await ref
        .read(recordingRepositoryProvider)
        .delete(recording.id);
    if (!context.mounted) return;
    _toast(context, result.isOk ? s.videoDeleted : s.videoSaveFailed);
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

