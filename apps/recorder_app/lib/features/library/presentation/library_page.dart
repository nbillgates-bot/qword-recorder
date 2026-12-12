import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
          itemBuilder: (_, i) => _SwipeableRow(recording: list[i]),
        );
      },
    );
  }
}

/// 单条录像的滑动操作。
///
/// 右滑 → 标记/取消纠纷；左滑 → 删除。两个动作都先回弹（Dismissible 不真的移除
/// 这一项），数据变化后由 provider 重新拉取列表，避免列表项状态和数据不同步。
class _SwipeableRow extends ConsumerWidget {
  const _SwipeableRow({required this.recording});

  final Recording recording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.colors;
    final isDisputed = recording.isDisputed;

    return Dismissible(
      key: ValueKey(recording.id),
      // 两个方向都不真的移除：动作在这里做，列表由 provider 刷新。
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _toggleDisputed(context, ref);
          return false;
        }
        final ok = await _confirmDelete(context);
        if (ok != true) return false;
        await _delete(context, ref);
        return false;
      },
      background: _SwipeBackground(
        color: isDisputed ? c.textSecondary : c.warning,
        icon: isDisputed ? Icons.report_off_outlined : Icons.report_outlined,
        label: isDisputed ? s.videoUnmarkDisputed : s.videoMarkDisputed,
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _SwipeBackground(
        color: c.danger,
        icon: Icons.delete_outline_rounded,
        label: s.videoDelete,
        alignment: Alignment.centerRight,
      ),
      child: ColoredBox(
        color: c.background,
        child: RecordingTile(recording: recording),
      ),
    );
  }

  Future<void> _toggleDisputed(BuildContext context, WidgetRef ref) async {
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
    _toast(
      context,
      result.isOk
          ? s.videoSaveFailed
          : (wasDisputed ? s.videoUnmarkedDisputed : s.videoMarkedDisputed),
    );
  }

  Future<bool?> _confirmDelete(BuildContext context) {
    final s = context.s;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.videoDeleteTitle),
        content: Text(s.videoDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.videoDelete),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final s = context.s;
    // 先删文件再删记录：文件删不掉时保留记录，用户还能再试。
    for (final l in recording.locations) {
      if (l.kind != StorageKind.device || l.uri.isEmpty) continue;
      final file = File(l.uri);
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

/// 滑动时露出的底层提示条。
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignment,
  });

  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: c.onBrand),
          const SizedBox(width: AppSpacing.sm),
          Text(
            label,
            style: AppTextStyles.label.copyWith(color: c.onBrand),
          ),
        ],
      ),
    );
  }
}
