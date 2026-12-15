import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_recorder/rec_recorder.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../../app/providers.dart';
import '../../../../l10n/strings_ext.dart';
import '../../../../shared/debug_overlay.dart';
import '../../../../shared/recording_kind_ui.dart';
import '../../application/record_controller.dart';

/// 相机预览区：真实相机纹理 + 状态角标 + 水印预览 + 调试浮层。
class RecordPreview extends ConsumerStatefulWidget {
  const RecordPreview({
    super.key,
    this.aspectRatio = 4 / 3,
    this.fill = false,
  });

  final double aspectRatio;

  /// 铺满父容器（不看 aspectRatio，用 BoxFit.cover 裁切）。
  /// 手机录制页用它让镜头占满整屏，所见即录到的。
  final bool fill;

  @override
  ConsumerState<RecordPreview> createState() => _RecordPreviewState();
}

class _RecordPreviewState extends ConsumerState<RecordPreview> {
  /// 手势缩放时的基准倍数。双指捏合按「起始倍数 × 比例」算，
  /// 不能每帧在上一帧结果上累乘，否则会指数级漂。
  double _zoomAtGestureStart = 1;

  /// 当前生效的倍数，手势结束时作为下一次的起点。
  double _currentZoom = 1;

  @override
  void initState() {
    super.initState();
    // 相机由 RecordController 负责启动（它要等预览就绪才能开录），
    // 这里只取纹理 ID。纹理注册完成的信号来得晚，所以轮询几次直到拿到为止。
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTexture());
  }

  /// 双指捏合缩放。用户捏的时候实时改相机倍数，松手后保持。
  /// 录制画面会跟着变——这是用户主动操作，不是识别的自动行为。
  void _onScaleStart(ScaleStartDetails _) {
    _zoomAtGestureStart = _currentZoom;
  }

  Future<void> _onScaleUpdate(ScaleUpdateDetails details) async {
    if (details.pointerCount < 2) return;
    final target = (_zoomAtGestureStart * details.scale).clamp(1.0, 8.0);
    _currentZoom = target;
    await ref.read(recorderProvider).setZoomFactor(target);
  }

  /// 松手即停在当前倍数，不做惯性——相机变焦带惯性会晃得人晕。
  void _onScaleEnd(ScaleEndDetails details) {}

  Future<void> _loadTexture() async {
    for (var attempt = 0; attempt < 20; attempt++) {
      if (!mounted) return;
      final id = await ref
          .read(previewTextureProvider.future)
          .catchError((Object _) => null);
      if (!mounted) return;
      if (id != null && id > 0) {
        ref.invalidate(previewTextureProvider);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      ref.invalidate(previewTextureProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final recorder = ref.watch(
      recordControllerProvider.select((s) => s.recorder),
    );
    final texture = ref.watch(previewTextureProvider);
    final content = ClipRRect(
        borderRadius: widget.fill ? BorderRadius.zero : AppRadius.lgAll,
        child: ColoredBox(
          color: c.preview,
          child: Stack(
            fit: StackFit.expand,
            children: [
              texture.maybeWhen(
                data: (id) => id == null
                    ? _CameraPlaceholder()
                    : _CameraTexture(textureId: id),
                orElse: _CameraPlaceholder.new,
              ),
              if (recorder.isRecording)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.lgAll,
                      border: Border.all(color: c.recording, width: 3),
                    ),
                  ),
                ),
              const _DebugOverlay(),
              Positioned(
                top: AppSpacing.md,
                left: AppSpacing.md,
                right: AppSpacing.md,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StatusBadge(state: recorder),
                    const SizedBox(height: AppSpacing.xs),
                    const _PreviewHint(),
                  ],
                ),
              ),
              // 录制中不再叠这一层：原生已经把同样的水印烧进帧里了，
              // 而且烧水印后的帧就是拿去显示的那一帧，屏幕上已经有一份。
              // 再叠一层会变成两份重叠的文字。
              // 不录制时这一层才有意义——它预览"录下来会长什么样"。
              if (!recorder.isRecording)
                Positioned(
                  left: AppSpacing.md,
                  right: AppSpacing.md,
                  bottom: AppSpacing.md,
                  child: _WatermarkPreview(state: recorder),
                ),
            ],
          ),
        ),
      );

    // 双指捏合缩放。放在最外层，整个预览区都能捏。
    final interactive = GestureDetector(
      onScaleStart: _onScaleStart,
      onScaleUpdate: _onScaleUpdate,
      onScaleEnd: _onScaleEnd,
      child: content,
    );

    // 铺满模式由外层给高度；非铺满模式按宽高比撑开。
    if (widget.fill) return SizedBox.expand(child: interactive);
    return AspectRatio(aspectRatio: widget.aspectRatio, child: interactive);
  }
}

/// 相机画面。平台层把预览输出到 Flutter 纹理，这里直接渲染。
class _CameraTexture extends StatelessWidget {
  const _CameraTexture({required this.textureId});

  final int textureId;

  @override
  Widget build(BuildContext context) =>
      Texture(textureId: textureId, filterQuality: FilterQuality.low);
}

class _CameraPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.videocam_outlined,
            size: AppIconSizes.xl,
            color: c.onPreview.withValues(alpha: 0.3),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.s.recordNoCamera,
            style: AppTextStyles.caption.copyWith(
              color: c.onPreview.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// 调试浮层：画出最近一次识别到的条码框与当前变焦倍数。
/// 只在设置里打开“调试浮层”时显示，用于验证自动识别与自动放大。
class _DebugOverlay extends ConsumerWidget {
  const _DebugOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(debugOverlayProvider)) return const SizedBox.shrink();
    final recorder = ref.watch(recorderProvider);
    if (recorder is! PlatformRecorder) return const SizedBox.shrink();
    return StreamBuilder<BarcodeBox>(
      stream: recorder.barcodeBoxes,
      builder: (context, snapshot) {
        final box = snapshot.data;
        if (box == null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) => CustomPaint(
            painter: _BoxPainter(
              box: box,
              color: context.colors.brand,
              size: Size(constraints.maxWidth, constraints.maxHeight),
            ),
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: _Diagnostics(box: box),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 识别诊断条。模拟器没有摄像头，只能靠真机截图定位问题，
/// 把判断所需的关键数字直接画在屏幕上。
class _Diagnostics extends StatelessWidget {
  const _Diagnostics({required this.box});

  final BarcodeBox box;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final detected = box.boxWidth > 0;
    final lines = [
      detected
          ? '框 ${(box.boxWidth * 100).toStringAsFixed(0)}%  ${box.decoded ? "已解码" : "未解码"}'
          : '未检测到条码',
      '变焦 ${box.zoom.toStringAsFixed(2)}x  方向 ${box.orientation}',
      if (!detected) '连续 ${box.framesWithout} 帧无框',
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.preview.withValues(alpha: 0.55),
        borderRadius: AppRadius.smAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final l in lines)
              Text(
                l,
                style: AppTextStyles.caption.copyWith(
                  color: detected ? c.success : c.warning,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter({required this.box, required this.color, required this.size});

  final BarcodeBox box;
  final Color color;
  final Size size;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(
      Rect.fromLTRB(
        box.left * size.width,
        box.top * size.height,
        box.right * size.width,
        box.bottom * size.height,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BoxPainter old) => old.box != box;
}

/// 画面顶部的小字说明：连续录像已开启、扫到新面单自动开新录像。
/// 字号比正文小一档，带阴影保证在亮画面（面单白底）上也看得清。
class _PreviewHint extends StatelessWidget {
  const _PreviewHint();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text(
      context.s.recordPreviewHint,
      style: AppTextStyles.caption.copyWith(
        fontSize: 11,
        height: 1.3,
        color: c.onPreview.withValues(alpha: 0.85),
        shadows: [Shadow(color: c.preview, blurRadius: 4)],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.state});

  final RecorderState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final started = state.startedAt;
    if (!state.isRecording || started == null) {
      return _pill(c, c.preview.withValues(alpha: 0.6), s.recordReady);
    }
    return RecTickerBuilder(
      builder: (_, now) => _pill(
        c,
        c.recording,
        '${s.recordRecording}  ${formatDuration(now.difference(started))}',
        showDot: true,
      ),
    );
  }

  Widget _pill(AppColors c, Color bg, String text, {bool showDot = false}) =>
      DecoratedBox(
        decoration: BoxDecoration(color: bg, borderRadius: AppRadius.pillAll),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDot) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.onPreview,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: AppSpacing.sm),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                text,
                style: AppTextStyles.mono.copyWith(
                  color: c.onPreview,
                  fontSize: AppTextStyles.label.fontSize,
                ),
              ),
            ],
          ),
        ),
      );
}

/// 与烧进视频的水印同一规则（buildWatermarkLines），所见即所得。
/// 未开录时预览"这里将来会长什么样"。录制中不显示——那时原生已经把
/// 一模一样的水印烧进画面了，再叠一层就是两份重影。
class _WatermarkPreview extends ConsumerWidget {
  const _WatermarkPreview({required this.state});

  final RecorderState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final no = state.trackingNo;
    final lines = no != null && no.isNotEmpty
        ? buildWatermarkLines(
            trackingNo: no,
            kindLabel: (state.kind ?? RecordingKind.shipment).label(context.s),
            operatorName: ref.watch(operatorNameProvider),
          )
        : const <String>[];
    final style = AppTextStyles.mono.copyWith(
      color: c.onPreview,
      fontSize: AppTextStyles.caption.fontSize,
      shadows: [Shadow(color: c.preview, blurRadius: 4)],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        RecTickerBuilder(
          builder: (_, now) => Text(formatFullDateTime(now), style: style),
        ),
        for (final line in lines) Text(line, style: style),
      ],
    );
  }
}
