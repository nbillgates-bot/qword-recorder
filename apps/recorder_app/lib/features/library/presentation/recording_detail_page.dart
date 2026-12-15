import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../app/providers.dart';
import '../../../l10n/strings_ext.dart';
import '../../../shared/recording_kind_ui.dart';
import '../../../shared/recording_tile.dart';
import '../../subscription/application/subscription_gate.dart';
import '../application/detail_providers.dart';
import '../application/photo_saver.dart';

/// 录像详情：进来即自动播放，下面挂单号的全部片段和操作。
///
/// 一个单号可以有多段录像（补录、退货），这里列全，点哪段播哪段。
class RecordingDetailPage extends ConsumerStatefulWidget {
  const RecordingDetailPage({super.key, required this.recording});

  final Recording recording;

  @override
  ConsumerState<RecordingDetailPage> createState() =>
      _RecordingDetailPageState();
}

class _RecordingDetailPageState extends ConsumerState<RecordingDetailPage> {
  late Recording _current = widget.recording;
  VideoPlayerController? _player;
  String? _error;
  bool _busy = false;

  /// 同单号多段时用 PageView 左右滑动换段；只有一段时为 null。
  PageController? _pager;

  /// 正在滑动的段下标，用来避免 onPageChanged 和点列表互相打架。
  int? _pagerIndex;

  @override
  void initState() {
    super.initState();
    // 让同单号片段列表能拿到当前单号。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(currentRecordingProvider.notifier).set(_current);
      }
    });
    _open(_current);
  }

  @override
  void dispose() {
    _player?.dispose();
    _pager?.dispose();
    super.dispose();
  }

  Future<void> _open(Recording recording) async {
    final old = _player;
    _player = null;
    if (mounted) setState(() => _error = null);
    await old?.dispose();

    final path = _localPathFor(recording);
    if (path == null) {
      if (mounted) setState(() => _error = context.s.videoNoLocalCopy);
      return;
    }
    if (!File(path).existsSync()) {
      if (mounted) setState(() => _error = context.s.videoFileMissing);
      return;
    }
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
    } on Object catch (e) {
      await controller.dispose();
      if (!mounted) return;
      setState(() => _error = '${context.s.videoCannotPlay}\n$e');
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    // 证据视频通常不长，进来直接播，不用再点一次播放。
    await controller.setLooping(false);
    await controller.play();
    setState(() {
      _player = controller;
      _current = recording;
    });
    ref.read(currentRecordingProvider.notifier).set(recording);
  }

  String? _localPathFor(Recording r) {
    // 库里存的是相对 Documents 的路径（旧数据可能是已失效的绝对路径），
    // 这里拼回本机当前容器下的真实位置，否则 App 更新后一条都打不开。
    final docs = ref.read(documentsPathProvider);
    for (final l in r.locations) {
      if (l.kind == StorageKind.device && l.uri.isNotEmpty) {
        return resolveMediaPath(l.uri, docs);
      }
    }
    return null;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 所有会改数据或碰系统能力（相册、分享）的操作共用：置忙 → 执行 → 取消忙。
  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? message;
    try {
      message = await action();
    } on Object catch (e) {
      message = '$e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (message != null) _toast(message);
  }

  Future<void> _toggleDisputed() async {
    final s = context.s;
    await _run(() async {
      final tags = {..._current.tags};
      final wasDisputed = tags.contains(RecordingTags.disputed);
      wasDisputed ? tags.remove(RecordingTags.disputed) : tags.add(RecordingTags.disputed);
      final updated = _current.copyWith(
        tags: tags,
        meta: _current.meta.touch(
          deviceId: _current.meta.deviceId,
          now: DateTime.now(),
        ),
      );
      final saved =
          (await ref.read(recordingRepositoryProvider).save(updated)).valueOrNull;
      if (saved == null) return s.videoSaveFailed;
      if (mounted) setState(() => _current = saved);
      return wasDisputed ? s.videoUnmarkedDisputed : s.videoMarkedDisputed;
    });
  }

  /// 保存到相册是会员功能：未订阅先引导订阅，买完回来接着存。
  Future<void> _saveToGallery() async {
    final s = context.s;
    if (!await ensureSubscribed(context, ref)) return;
    if (!mounted) return;
    await _run(() async {
      final path = _localPathFor(_current);
      if (path == null || !File(path).existsSync()) return s.videoFileMissing;
      // 必须带相册名（album）：用户要在系统相册里一眼找到举证视频。
      // 这要求 iOS 的 NSPhotoLibraryUsageDescription，缺了会被系统直接杀进程。
      final outcome = await ref
          .read(photoSaverProvider)
          .saveVideo(path, album: s.appName);
      return switch (outcome) {
        PhotoSaveOutcome.saved => s.videoSavedToGallery,
        PhotoSaveOutcome.limited => s.videoSaveLimited,
        PhotoSaveOutcome.denied => s.videoSavePermissionDenied,
        PhotoSaveOutcome.missing => s.videoFileMissing,
        PhotoSaveOutcome.noSpace => s.videoSaveNoSpace,
        PhotoSaveOutcome.failed => s.videoSaveFailed,
      };
    });
  }

  /// 分享给微信、钉钉、邮件等（会员功能）。
  ///
  /// 走系统分享面板，装了微信就会出现在里面——不接微信 SDK，也就不需要 AppID
  /// 和后台配置。三件事之前没做，导致点了像没反应：
  ///   1. 文件名是 Documents 里的 UUID 名字，对方根本看不出是哪一单；
  ///   2. iPad / 横屏必须给面板一个定位矩形，否则 share_plus 直接报错；
  ///   3. 分享被系统拒掉时返回 null，页面什么都不提示。
  Future<void> _share() async {
    final s = context.s;
    // 分享也是会员功能：未订阅先走同一个订阅入口，买成回来接着分享。
    if (!await ensureSubscribed(context, ref)) return;
    if (!mounted) return;
    final path = _localPathFor(_current);
    if (path == null || !File(path).existsSync()) {
      _toast(s.videoFileMissing);
      return;
    }
    try {
      final copy = _shareCopy(path);
      final result = await Share.shareXFiles(
        [XFile(copy.path, mimeType: 'video/mp4')],
        subject: _current.trackingNo,
        sharePositionOrigin: _shareOrigin(),
      );
      if (result.status == ShareResultStatus.unavailable) {
        _toast(s.videoShareFailed);
      }
    } on Object catch (e) {
      debugPrint('分享失败：$e');
      _toast(s.videoShareFailed);
    }
  }

  /// 复制一份改成「单号_拍摄时间.mp4」再分享：微信里对方看到的就是这个文件名，
  /// 能直接对上是哪一单。临时目录每次都清空，只留当前这一份。
  File _shareCopy(String source) {
    final dir = Directory('${Directory.systemTemp.path}/share');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final trackingNo = _current.trackingNo.trim();
    final label = trackingNo.isEmpty ? '录像' : trackingNo;
    final at = _current.startedAt;
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${at.year}${two(at.month)}${two(at.day)}_${two(at.hour)}${two(at.minute)}${two(at.second)}';
    final name = '${_safeFileName(label)}_$stamp.mp4';
    return File(source).copySync('${dir.path}/$name');
  }

  /// 去掉文件名里不能出现的字符（单号一般只有数字和字母，防一手）。
  String _safeFileName(String raw) =>
      raw.replaceAll(RegExp(r'[\\/:*?"<>|\s]'), '');

  /// 分享面板在 iPad、横屏下必须锚定到屏幕上的一个矩形，否则系统拒绝展示。
  Rect _shareOrigin() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return const Rect.fromLTWH(0, 0, 1, 1);
    }
    final origin = box.localToGlobal(Offset.zero);
    return Rect.fromCenter(
      center: origin + Offset(box.size.width / 2, box.size.height - 1),
      width: 1,
      height: 1,
    );
  }

  Future<void> _delete() async {
    final s = context.s;
    final confirmed = await showDialog<bool>(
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
    if (confirmed != true) return;
    await _run(() async {
      // 先删文件再删记录：文件删不掉时保留记录，用户还能再试一次。
      final path = _localPathFor(_current);
      if (path != null) {
        final file = File(path);
        if (file.existsSync()) {
          try {
            file.deleteSync();
          } on Object catch (e) {
            return '${s.videoDelete}: $e';
          }
        }
      }
      final result =
          await ref.read(recordingRepositoryProvider).delete(_current.id);
      if (!result.isOk) return s.videoSaveFailed;
      if (!mounted) return null;
      // 详情页是盖在列表上的，删完退回列表，列表会随数据变化自动刷新。
      context.pop();
      return null;
    });
  }

  /// 在同一页换播另一段，播放器重开，页面不重建。
  void _selectSegment(Recording r) {
    if (r.id == _current.id) return;
    _open(r);
    // 从下面列表点进来的，翻页器也要跟过去，否则左右滑动会跳回旧位置。
    final list = ref.read(segmentsProvider).asData?.value ?? const <Recording>[];
    final i = list.indexWhere((e) => e.id == r.id);
    if (i >= 0 && _pager?.hasClients == true && _pagerIndex != i) {
      _pagerIndex = i;
      _pager!.animateToPage(
        i,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  /// 左右滑动换段：页面动了才真正切播放器。
  void _onPageChanged(List<Recording> list, int index) {
    if (index < 0 || index >= list.length) return;
    _pagerIndex = index;
    final r = list[index];
    if (r.id == _current.id) return;
    _open(r);
  }

  /// 播放区。同单号有多段时外面套一层 PageView，左右滑动直接换下一条，
  /// 不用退出页面再从列表里点。
  Widget _buildPlayer() {
    final segments =
        ref.watch(segmentsProvider).asData?.value ?? const <Recording>[];
    final index = segments.indexWhere((r) => r.id == _current.id);
    if (segments.length < 2 || index < 0) {
      return _Player(controller: _player, error: _error);
    }
    _pagerIndex ??= index;
    _pager ??= PageController(initialPage: index);
    final c = context.colors;
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 9 / 16,
          child: PageView.builder(
            controller: _pager,
            itemCount: segments.length,
            onPageChanged: (i) => _onPageChanged(segments, i),
            itemBuilder: (_, i) => i == index
                ? _Player(controller: _player, error: _error)
                // 滑到一半露出来的相邻段只占位，不另开播放器——同时解码两路
                // 视频在低端机上会明显掉帧。
                : _SegmentPlaceholder(recording: segments[i], index: i, total: segments.length),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.swipe_rounded, size: AppIconSizes.sm, color: c.textMuted),
            const SizedBox(width: AppSpacing.xxs),
            Text(
              '${index + 1} / ${segments.length}',
              style: AppTextStyles.caption.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(_current.trackingNo.isEmpty ? s.videoUntitled : _current.trackingNo),
        actions: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(right: AppSpacing.lg),
              child: Center(
                child: SizedBox.square(
                  dimension: AppIconSizes.md,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                _buildPlayer(),
                const SizedBox(height: AppSpacing.lg),
                _Meta(recording: _current),
                _Segments(currentId: _current.id, onSelect: _selectSegment),
              ],
            ),
          ),
        ],
      ),
      // 操作放底部常驻：视频很长时不用滚回去找按钮。
      bottomNavigationBar: _Actions(
        recording: _current,
        onSave: _saveToGallery,
        onToggleDisputed: _toggleDisputed,
        onDelete: _delete,
        onShare: _share,
      ),
    );
  }
}

/// 滑动时露出来的相邻片段。深底 + 时间，明示"这是另一段"。
class _SegmentPlaceholder extends StatelessWidget {
  const _SegmentPlaceholder({
    required this.recording,
    required this.index,
    required this.total,
  });

  final Recording recording;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: AppRadius.lgAll,
      child: ColoredBox(
        color: c.preview,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.videocam_outlined,
                size: AppIconSizes.xl,
                color: c.onPreview.withValues(alpha: 0.6),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                formatShortDateTime(recording.startedAt),
                style: AppTextStyles.mono.copyWith(
                  color: c.onPreview.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                '${index + 1} / $total',
                style: AppTextStyles.caption.copyWith(
                  color: c.onPreview.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放区：有控制器时显示视频 + 进度条，否则显示错误或加载中。
class _Player extends StatelessWidget {
  const _Player({required this.controller, required this.error});

  final VideoPlayerController? controller;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final player = controller;
    return ClipRRect(
      borderRadius: AppRadius.lgAll,
      child: ColoredBox(
        color: c.preview,
        child: AspectRatio(
          aspectRatio: player?.value.aspectRatio ?? 9 / 16,
          child: switch ((player, error)) {
            (_, final String e) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    e,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(color: c.onPreview),
                  ),
                ),
              ),
            (final VideoPlayerController p, _) when p.value.isInitialized =>
              _VideoSurface(controller: p),
            _ => Center(child: CircularProgressIndicator(color: c.onPreview)),
          },
        ),
      ),
    );
  }
}

class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: () {
        final p = controller.value;
        p.isPlaying ? controller.pause() : controller.play();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              colors: VideoProgressColors(
                playedColor: c.brand,
                bufferedColor: c.onPreview.withValues(alpha: 0.4),
                backgroundColor: c.onPreview.withValues(alpha: 0.2),
              ),
            ),
          ),
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.xl,
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (context, value, _) => Icon(
                value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: c.onPreview,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 底部常驻操作栏。顺序固定：保存到相册 → 纠纷标记 → 删除 → 分享。
/// 每个按钮等宽平分，四列铺满，不换行。
class _Actions extends StatelessWidget {
  const _Actions({
    required this.recording,
    required this.onSave,
    required this.onToggleDisputed,
    required this.onDelete,
    required this.onShare,
  });

  final Recording recording;
  final VoidCallback onSave;
  final VoidCallback onToggleDisputed;
  final VoidCallback onDelete;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final isDisputed = recording.isDisputed;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: _Action(
                  icon: Icons.download_outlined,
                  label: s.videoSaveToGallery,
                  onTap: onSave,
                ),
              ),
              Expanded(
                child: _Action(
                  icon: isDisputed
                      ? Icons.report_off_outlined
                      : Icons.report_outlined,
                  label: isDisputed ? s.videoUnmarkDisputed : s.videoMarkDisputed,
                  color: isDisputed ? c.danger : null,
                  onTap: onToggleDisputed,
                ),
              ),
              Expanded(
                child: _Action(
                  icon: Icons.delete_outline_rounded,
                  label: s.videoDelete,
                  color: c.danger,
                  onTap: onDelete,
                ),
              ),
              Expanded(
                child: _Action(
                  icon: Icons.ios_share_rounded,
                  label: s.videoShare,
                  onTap: onShare,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 底部操作栏的一格：图标在上、文字在下，竖排更省横向空间，
/// 四个中文标签（保存到相册 / 标记为纠纷 / 删除 / 分享）在窄屏也放得下。
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mdAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSizes.lg, color: fg),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// 录像元数据：单号、类型、时间、时长、大小、指纹。
class _Meta extends StatelessWidget {
  const _Meta({required this.recording});

  final Recording recording;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final r = recording;
    final rows = <(String, String)>[
      (s.videoTrackingNo, r.trackingNo.isEmpty ? s.videoUntitled : r.trackingNo),
      (s.videoKindLabel, r.kind.label(s)),
      (s.videoStartedAt, formatFullDateTime(r.startedAt)),
      (s.videoDuration, formatDuration(r.duration)),
      (s.videoSize, formatBytes(r.sizeBytes)),
      (
        s.videoFingerprint,
        r.segmentHashes.isEmpty ? s.videoFingerprintMissing : r.segmentHashes.first,
      ),
    ];
    return RecGroupedList(
      title: s.videoDetailTitle,
      children: [
        for (final (label, value) in rows)
          RecListTile(
            title: label,
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: AppTextStyles.caption.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 同一单号的其他录像。只有多段时才显示，一段时不占地方。
/// 点其中一段直接在这一页换播，不再叠一层页面。
class _Segments extends ConsumerWidget {
  const _Segments({required this.currentId, required this.onSelect});

  final String currentId;
  final ValueChanged<Recording> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final list =
        ref.watch(segmentsProvider).asData?.value ?? const <Recording>[];
    if (list.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: RecGroupedList(
        title: s.videoSegmentsTitle,
        children: [
          for (final r in list)
            if (r.id == currentId)
              // 当前正在播的这一段不重复给入口，避免点了没反应。
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    Text(
                      formatShortDateTime(r.startedAt),
                      style: AppTextStyles.mono.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    RecTag(label: s.filterAll, tone: RecTone.brand),
                    const Spacer(),
                    Text(
                      formatBytes(r.sizeBytes),
                      style: AppTextStyles.caption.copyWith(
                        color: context.colors.textMuted,
                      ),
                    ),
                  ],
                ),
              )
            else
              RecordingTile(recording: r, onTap: () => onSelect(r)),
        ],
      ),
    );
  }
}
