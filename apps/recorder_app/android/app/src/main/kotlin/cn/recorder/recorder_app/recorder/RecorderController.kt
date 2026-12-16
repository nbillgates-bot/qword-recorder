package cn.recorder.recorder_app.recorder

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.SurfaceTexture
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.Size
import android.view.Surface
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraEffect
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.MeteringPointFactory
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceRequest
import androidx.camera.core.ZoomState
import androidx.camera.effects.OverlayEffect
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder as VideoRecorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.zxing.ResultPoint
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min

/**
 * 录制核心（Android）。
 *
 * 设计要点：
 * - 预览画面通过 Flutter Texture 显示，避免 PlatformView 与相机会话的层级问题。
 * - 预览、分析（ZXing 识别）、录像（VideoCapture）同时挂在同一个 CameraX 会话上，
 *   录制过程中持续识别，识别到新单号由 Dart 侧决定是否切单。
 * - 水印用 OverlayEffect 逐帧绘制到录像帧上，不做录后转码。
 * - 识别到条码后设置对焦/测光点，并在条码过小时自动提升变焦倍数，倍数有上限。
 */
@SuppressLint("UnsafeOptInUsageError")
@OptIn(ExperimentalCamera2Interop::class)
class RecorderController(
    private val context: Context,
    private val activity: Activity,
    private val messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val TAG = "RecorderController"
        private const val METHOD_CHANNEL = "recorder/methods"
        private const val EVENT_CHANNEL = "recorder/events"

        /** 条码在画面中的宽度低于该比例时，自动放大。 */
        private const val AUTO_ZOOM_BARCODE_WIDTH = 0.22f

        /** 条码大到该比例才缩回广角。与放大阈值之间留迟滞，避免画面来回抖动。 */
        private const val AUTO_ZOOM_RELEASE_WIDTH = 0.42f

        /** 多久没识别到面单就缩回 1x，换下一件货时不会卡在放大状态。 */
        private const val ZOOM_IDLE_RESET_MS = 2500L

        /** 自动变焦上限，避免数码变焦把画面放大成马赛克。 */
        private const val MAX_AUTO_ZOOM = 3.0f

        /** 同一单号的去重窗口，防止面单一直在画面里被反复上报。 */
        private const val SAME_CODE_COOLDOWN_MS = 1500L

        /**
         * 水印左边距：预览层时间戳用 AppSpacing.lg = 16pt，铺在 375pt 宽的屏幕上，
         * 折到 1080 宽就是 4.27% ≈ 46px。以前写死 40f，跟屏幕上看到的差一点。
         */
        private const val WATERMARK_MARGIN_X = 46f

        /** 分析与预览统一使用的画面尺寸，坐标换算以此为准。 */
        private val ANALYSIS_SIZE = Size(1280, 720)

    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val analysisExecutor = Executors.newSingleThreadExecutor()
    private val barcodeReader = BarcodeReader()

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var events: EventChannel.EventSink? = null

    private var textureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var surfaceTexture: SurfaceTexture? = null
    private var surface: Surface? = null

    private var provider: ProcessCameraProvider? = null
    private var camera: androidx.camera.core.Camera? = null
    private var videoCapture: VideoCapture<VideoRecorder>? = null
    private var overlayEffect: OverlayEffect? = null
    private var activeRecording: Recording? = null

    private var watermarkLines: List<String> = emptyList()
    private var recordingFile: File? = null
    private var startedAt: Long = 0L
    private var isRecording = false

    private var autoZoomEnabled = true
    private var debugOverlayEnabled = false
    private var lastCode: String? = null
    private var lastCodeAt = 0L

    /** 最近一次识别到任何面单（含冷却期内的重复帧），空闲回落用它判断。 */
    private var lastBarcodeAt = 0L
    private var lastManualZoom: Float? = null

    fun attach() {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    fun detach() {
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        stopRecordingInternal()
        provider?.unbindAll()
        surfaceTexture?.release()
        surface?.release()
        textureEntry?.release()
        analysisExecutor.shutdown()
    }

    // ---------------------------------------------------------------- channels

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startPreview" -> startPreview(result)
            "startRecording" -> startRecording(call, result)
            "stopRecording" -> stopRecording(result)
            "setWatermark" -> {
                // 先开录、后识别出单号：画面继续录，只换烧进去的文字。
                watermarkLines = call.argument<List<String>>("watermarkLines") ?: emptyList()
                result.success(null)
            }
            "setZoom" -> {
                val zoom = (call.argument<Double>("zoom") ?: 1.0).toFloat()
                lastManualZoom = zoom
                camera?.cameraControl?.setZoomRatio(zoom)
                result.success(null)
            }
            "injectFrame" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("args", "path required", null)
                } else {
                    val bmp = android.graphics.BitmapFactory.decodeFile(path)
                    if (bmp == null) {
                        result.error("io", "cannot decode $path", null)
                    } else {
                        injectGrayscaleFrame(bmp)
                        bmp.recycle()
                        result.success(null)
                    }
                }
            }
            "setDebugOverlay" -> {
                debugOverlayEnabled = call.argument<Boolean>("enabled") ?: false
                result.success(null)
            }
            "setAutoZoom" -> {
                autoZoomEnabled = call.argument<Boolean>("enabled") ?: true
                if (!autoZoomEnabled) lastManualZoom?.let {
                    camera?.cameraControl?.setZoomRatio(it)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    // ----------------------------------------------------------------- camera

    private fun startPreview(result: MethodChannel.Result) {
        if (!hasCameraPermission()) {
            result.error("permission", "Camera permission not granted", null)
            return
        }
        if (provider != null) {
            result.success(null)
            return
        }
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            try {
                bindUseCases(future.get())
                result.success(null)
            } catch (e: Exception) {
                Log.e(TAG, "startPreview failed", e)
                result.error("camera", e.message, null)
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun hasCameraPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    private fun bindUseCases(cameraProvider: ProcessCameraProvider) {
        provider = cameraProvider
        cameraProvider.unbindAll()

        val entry = textureEntry ?: throw IllegalStateException("texture not bound")
        val texture = entry.surfaceTexture()
        texture.setDefaultBufferSize(ANALYSIS_SIZE.width, ANALYSIS_SIZE.height)
        surfaceTexture = texture
        surface = Surface(texture)

        val preview = Preview.Builder().build()
        preview.setSurfaceProvider { request: SurfaceRequest ->
            // 预览直接输出到 Flutter 的纹理表面。
            val s = surface
            if (s != null && !request.isServiced) {
                request.provideSurface(s, ContextCompat.getMainExecutor(context)) { }
            } else {
                request.willNotProvideSurface()
            }
        }

        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_YUV_420_888)
            .setTargetResolution(ANALYSIS_SIZE)
            .build()
        analysis.setAnalyzer(analysisExecutor) { image -> analyze(image) }

        val videoRecorder = VideoRecorder.Builder()
            .setQualitySelector(
                QualitySelector.fromOrderedList(listOf(Quality.FHD, Quality.HD, Quality.SD)),
            )
            .build()
        val capture = VideoCapture.withOutput(videoRecorder)

        // 参数顺序：作用目标、队列深度、Handler、错误回调。
        // 同时作用于预览和录像，水印才既能在屏幕上看到又被烧进视频。
        val effect = OverlayEffect(
            CameraEffect.PREVIEW or CameraEffect.VIDEO_CAPTURE,
            0,
            mainHandler,
        ) { throwable -> Log.e(TAG, "overlay error", throwable) }
        effect.setOnDrawListener { frame ->
            val canvas = frame.overlayCanvas
            if (canvas != null) {
                canvas.drawColor(Color.TRANSPARENT, android.graphics.PorterDuff.Mode.CLEAR)
                drawWatermark(canvas)
            }
            true
        }
        overlayEffect = effect

        val builder = androidx.camera.core.UseCaseGroup.Builder()
            .addUseCase(preview)
            .addUseCase(analysis)
            .addUseCase(capture)
            .addEffect(effect)

        camera = cameraProvider.bindToLifecycle(
            activity as LifecycleOwner,
            CameraSelector.DEFAULT_BACK_CAMERA,
            builder.build(),
        )
        videoCapture = capture

        camera?.cameraInfo?.zoomState?.observe(activity) { z: ZoomState ->
            installedZoom = z.zoomRatio
        }
    }

    private var installedZoom = 1f

    // -------------------------------------------------------------- watermark

    private val watermarkPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 34f
        isFakeBoldText = true
        setShadowLayer(4f, 0f, 0f, Color.BLACK)
    }

    /** 水印画在画面左下：时间、类型+单号、打包员。时间逐帧取当前时间。 */
    private fun drawWatermark(canvas: Canvas) {
        val lines = watermarkLines
        if (lines.isEmpty()) return
        val now = java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.CHINA)
            .format(java.util.Date())
        val all = listOf(now) + lines
        val h = canvas.height.toFloat()
        val lineHeight = watermarkPaint.textSize * 1.5f
        var y = h - (all.size * lineHeight)
        for (line in all) {
            canvas.drawText(line, WATERMARK_MARGIN_X, y, watermarkPaint)
            y += lineHeight
        }
    }

    // ------------------------------------------------------------------ scan

    private fun analyze(image: ImageProxy) {
        try {
            relaxZoomIfIdle()
            val data = yuvToGray(image) ?: return
            val read = barcodeReader.decodeGray(data, image.width, image.height) ?: return
            onBarcode(read.text, read.points, image.width, image.height)
        } catch (e: Exception) {
            Log.w(TAG, "analyze failed: ${e.message}")
        } finally {
            image.close()
        }
    }

    /**
     * 调试注入：把一张图片当作一帧分析画面交给同一条识别链路。
     * 用于在没有真实相机的情况下验证“识别 → 开录 → 切单”，
     * 也便于用真实面单照片做回归测试。仅调试开关打开时可用。
     */
    fun injectGrayscaleFrame(bitmap: android.graphics.Bitmap) {
        if (!debugOverlayEnabled) {
            Log.w(TAG, "injectGrayscaleFrame ignored: debug overlay off")
            return
        }
        val w = bitmap.width
        val h = bitmap.height
        val gray = ByteArray(w * h)
        val row = IntArray(w)
        for (y in 0 until h) {
            bitmap.getPixels(row, 0, w, 0, y, w, 1)
            for (x in 0 until w) {
                val c = row[x]
                val r = (c shr 16) and 0xff
                val g = (c shr 8) and 0xff
                val b = c and 0xff
                // 与人眼感知接近的亮度权重，和相机亮度平面一致。
                gray[y * w + x] = ((r * 299 + g * 587 + b * 114) / 1000).toByte()
            }
        }
        val read = barcodeReader.decodeGray(gray, w, h) ?: run {
            Log.d(TAG, "inject: no barcode found")
            return
        }
        onBarcode(read.text, read.points, w, h)
    }

    /** YUV_420_888 → 灰度数组，ZXing 只需要亮度平面。 */
    private fun yuvToGray(image: ImageProxy): ByteArray? {
        val plane = image.planes.firstOrNull() ?: return null
        val buffer = plane.buffer
        val rowStride = plane.rowStride
        val pixelStride = plane.pixelStride
        val width = image.width
        val height = image.height
        if (pixelStride == 1 && rowStride == width) {
            return ByteArray(buffer.remaining()).also { buffer.get(it) }
        }
        val out = ByteArray(width * height)
        val row = ByteArray(rowStride)
        var offset = 0
        for (y in 0 until height) {
            val toRead = min(rowStride, buffer.remaining())
            if (toRead <= 0) break
            buffer.get(row, 0, toRead)
            var x = 0
            while (x < width && x * pixelStride < toRead) {
                out[offset + x] = row[x * pixelStride]
                x++
            }
            offset += width
        }
        return out
    }

    private fun onBarcode(raw: String, points: Array<ResultPoint>?, width: Int, height: Int) {
        val code = raw.trim()
        if (code.isEmpty()) return
        val now = System.currentTimeMillis()
        lastBarcodeAt = now
        if (code == lastCode && now - lastCodeAt < SAME_CODE_COOLDOWN_MS) {
            return
        }
        lastCode = code
        lastCodeAt = now

        if (points != null && points.isNotEmpty()) {
            val w = width.toFloat()
            val h = height.toFloat()
            val minX = points.minOf { it.x }.coerceIn(0f, w)
            val minY = points.minOf { it.y }.coerceIn(0f, h)
            val maxX = points.maxOf { it.x }.coerceIn(0f, w)
            val maxY = points.maxOf { it.y }.coerceIn(0f, h)
            val box = floatArrayOf(minX / w, minY / h, maxX / w, maxY / h)
            applyAutoZoom(box)
            focusAt(box)
            if (debugOverlayEnabled) {
                val zoom = camera?.cameraInfo?.zoomState?.value?.zoomRatio ?: 1f
                mainHandler.post {
                    events?.success(
                        mapOf(
                            "type" to "barcodeBox",
                            "left" to box[0].toDouble(),
                            "top" to box[1].toDouble(),
                            "right" to box[2].toDouble(),
                            "bottom" to box[3].toDouble(),
                            "zoom" to zoom.toDouble(),
                        ),
                    )
                }
            }
        }
        mainHandler.post { events?.success(mapOf("type" to "scan", "raw" to code, "source" to "camera")) }
    }

    /** 条码太小时自动加变焦；条码足够大时回落到 1x。幅度做阻尼，避免画面抖动。 */
    private fun applyAutoZoom(box: FloatArray) {
        if (!autoZoomEnabled || lastManualZoom != null) return
        val cam = camera ?: return
        val width = box[2] - box[0]
        val maxZoom = min(cam.cameraInfo.zoomState.value?.maxZoomRatio ?: 1f, MAX_AUTO_ZOOM)
        val target = when {
            width < AUTO_ZOOM_BARCODE_WIDTH -> min(maxZoom, installedZoom * 1.15f)
            width >= AUTO_ZOOM_RELEASE_WIDTH -> 1f
            // 迟滞区间内保持不动。
            else -> installedZoom
        }
        if (kotlin.math.abs(target - installedZoom) > 0.05f) {
            cam.cameraControl.setZoomRatio(target)
        }
    }

    /** 一段时间没识别到面单就缩回 1x，否则条码跑出画面后再也找不回来。 */
    private fun relaxZoomIfIdle() {
        if (!autoZoomEnabled || lastManualZoom != null) return
        if (System.currentTimeMillis() - lastBarcodeAt < ZOOM_IDLE_RESET_MS) return
        if (installedZoom <= 1.01f) return
        camera?.cameraControl?.setZoomRatio(1f)
    }

    /** 把对焦点和测光点设到条码中心。归一化坐标直接映射到分析流尺寸。 */
    private fun focusAt(box: FloatArray) {
        val cam = camera ?: return
        val cx = (box[0] + box[2]) / 2f
        val cy = (box[1] + box[3]) / 2f
        runCatching {
            val factory = object : MeteringPointFactory() {
                override fun convertPoint(x: Float, y: Float) =
                    android.graphics.PointF(
                        x * ANALYSIS_SIZE.width,
                        y * ANALYSIS_SIZE.height,
                    )
            }
            val mp = factory.createPoint(cx, cy)
            cam.cameraControl.startFocusAndMetering(
                FocusMeteringAction.Builder(
                    mp,
                    FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE,
                )
                    .setAutoCancelDuration(3, java.util.concurrent.TimeUnit.SECONDS)
                    .build(),
            )
        }.onFailure { Log.w(TAG, "focusAt failed: ${it.message}") }
    }

    // ------------------------------------------------------------- recording

    private fun startRecording(call: MethodCall, result: MethodChannel.Result) {
        if (isRecording) {
            result.error("state", "already recording", null)
            return
        }
        val capture = videoCapture
        if (capture == null) {
            result.error("camera", "preview not started", null)
            return
        }
        val trackingNo = call.argument<String>("trackingNo") ?: ""
        val lines = call.argument<List<String>>("watermarkLines") ?: emptyList()
        watermarkLines = lines
        val dir = File(context.filesDir, "recordings").apply { mkdirs() }
        val file = File(dir, "${sanitize(trackingNo)}_${System.currentTimeMillis()}.mp4")
        recordingFile = file
        startedAt = System.currentTimeMillis()
        isRecording = true

        val pending = capture.output.prepareRecording(
            context,
            FileOutputOptions.Builder(file).build(),
        )
        if (hasAudioPermission()) {
            pending.withAudioEnabled()
        }
        activeRecording = pending.start(ContextCompat.getMainExecutor(context)) { event ->
            when (event) {
                is VideoRecordEvent.Start -> {
                    events?.success(mapOf("type" to "state", "status" to "recording"))
                }
                is VideoRecordEvent.Finalize -> {
                    isRecording = false
                    if (event.hasError()) {
                        Log.e(TAG, "recording finalize error ${event.error}")
                        mainHandler.post {
                            events?.success(mapOf("type" to "state", "status" to "error"))
                        }
                    }
                }
                else -> Unit
            }
        }
        result.success(null)
    }

    private fun stopRecording(result: MethodChannel.Result) {
        val recording = activeRecording
        val file = recordingFile
        if (!isRecording || recording == null || file == null) {
            result.error("state", "not recording", null)
            return
        }
        // Finalize 是异步的，等到文件落盘后再算指纹回传给 Dart。
        recording.close()
        activeRecording = null
        isRecording = false
        mainHandler.postDelayed({
            watermarkLines = emptyList()
            if (!file.exists()) {
                result.error("io", "file missing", null)
                return@postDelayed
            }
            result.success(
                mapOf(
                    "segmentPaths" to listOf(file.absolutePath),
                    "segmentHashes" to listOf(sha256(file)),
                    "sizeBytes" to file.length(),
                ),
            )
        }, 600)
    }

    private fun stopRecordingInternal() {
        runCatching { activeRecording?.close() }
        activeRecording = null
        isRecording = false
        watermarkLines = emptyList()
    }

    private fun hasAudioPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun sanitize(s: String): String =
        s.replace(Regex("[^A-Za-z0-9_-]"), "_").ifEmpty { "rec" }

    /** 供 MainActivity 注入 Flutter 纹理入口。 */
    fun bindTexture(entry: TextureRegistry.SurfaceTextureEntry) {
        textureEntry = entry
    }
}
