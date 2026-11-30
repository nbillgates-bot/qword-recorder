package cn.recorder.recorder_app

import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import cn.recorder.recorder_app.recorder.RecorderController
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.view.TextureRegistry

class MainActivity : FlutterActivity() {

    private var controller: RecorderController? = null
    private var pendingPermission: ((Boolean) -> Unit)? = null

    companion object {
        private const val CAMERA_PERMISSION_REQUEST = 3301

        /** 与 Dart 侧对接的相机纹理 ID，录制页通过它显示预览。 */
        private var previewTextureId: Long? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 预览画面通过 Flutter 纹理显示，业务侧用 RecorderPreview(Texture(id)) 渲染。
        val registry = flutterEngine.renderer
        val entry = registry.createSurfaceTexture()
        previewTextureId = entry.id()

        val ctrl = RecorderController(
            context = this,
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
        ctrl.bindTexture(entry)
        ctrl.attach()
        controller = ctrl

        // 业务层通过这个通道拿到纹理 ID。
        io.flutter.plugin.common.MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "recorder/preview",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getTextureId" -> result.success(previewTextureId)
                "requestCameraPermission" -> requestCameraPermission { granted ->
                    result.success(granted)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CAMERA_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.invoke(granted)
            pendingPermission = null
        }
    }

    private fun requestCameraPermission(onResult: (Boolean) -> Unit) {
        val granted = ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) {
            onResult(true)
            return
        }
        pendingPermission = onResult
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO),
            CAMERA_PERMISSION_REQUEST,
        )
    }

    override fun onDestroy() {
        controller?.detach()
        controller = null
        super.onDestroy()
    }
}
