import 'dart:io';

import 'package:flutter/material.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_ui/rec_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../l10n/strings_ext.dart';
import '../../../shared/recording_kind_ui.dart';

/// 录像详情：播放视频 + 元数据。证据库和录制页的列表点进来都到这里。
///
/// 播放的是本机文件（StorageKind.device）。备份到局域网或网盘的位置暂不支持
/// 直接播放——那些位置要先下载回本机。
class RecordingDetailPage extends StatefulWidget {
  const RecordingDetailPage({super.key, required this.recording});

  final Recording recording;

  @override
  State<RecordingDetailPage> createState() => _RecordingDetailPageState();
}

class _RecordingDetailPageState extends State<RecordingDetailPage> {
  VideoPlayerController? _controller;
  String? _error;

  /// 本机文件路径。没有本机副本时为空，界面提示不可播放。
  String? get _localPath {
    for (final l in widget.recording.locations) {
      if (l.kind == StorageKind.device && l.uri.isNotEmpty) return l.uri;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final path = _localPath;
    if (path == null) {
      setState(() => _error = context.s.videoNoLocalCopy);
      return;
    }
    // 文件可能已被清理或同步走，先确认存在，否则播放器会给出难懂的报错。
    if (!File(path).existsSync()) {
      setState(() => _error = context.s.videoFileMissing);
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
    // 证据视频通常不长，进来直接播，省一次点击。
    await controller.play();
    setState(() => _controller = controller);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final r = widget.recording;
    return Scaffold(
      appBar: AppBar(title: Text(r.trackingNo.isEmpty ? s.videoUntitled : r.trackingNo)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                _Player(controller: _controller, error: _error),
                const SizedBox(height: AppSpacing.lg),
                _Meta(recording: r),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 播放区：有控制器时显示视频 + 控制条，否则显示错误或加载中。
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
            _ => Center(
                child: CircularProgressIndicator(color: c.onPreview),
              ),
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
          Center(child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          )),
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
