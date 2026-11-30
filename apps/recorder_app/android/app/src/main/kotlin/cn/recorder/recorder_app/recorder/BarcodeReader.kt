package cn.recorder.recorder_app.recorder

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ResultPoint
import com.google.zxing.common.HybridBinarizer

/** 一次识别结果：条码内容与四个角点（可能为空）。 */
data class BarcodeRead(val text: String, val points: Array<ResultPoint>?)

/**
 * 条码识别器（纯 Kotlin，不依赖 Android）。
 *
 * 抽出来的原因有两个：
 * 1. 可以写 JVM 单元测试，不需要相机就能验证识别正确性；
 * 2. 以后接入解码库（比如换更快的实现）时，只改这一个类。
 */
class BarcodeReader(
    formats: List<BarcodeFormat> = DEFAULT_FORMATS,
) {
    private val reader = MultiFormatReader().apply {
        setHints(
            mapOf(
                DecodeHintType.POSSIBLE_FORMATS to formats,
                DecodeHintType.TRY_HARDER to true,
            ),
        )
    }

    /**
     * 灰度亮度平面 → 条码。失败返回 null，不抛异常。
     * `data` 长度必须 >= width * height，按行优先排列。
     */
    fun decodeGray(data: ByteArray, width: Int, height: Int): BarcodeRead? {
        if (width <= 0 || height <= 0 || data.size < width * height) return null
        val source = PlanarYUVLuminanceSource(data, width, height, 0, 0, width, height, false)
        return try {
            val result = reader.decodeWithState(BinaryBitmap(HybridBinarizer(source)))
            BarcodeRead(result.text, result.resultPoints)
        } catch (_: Exception) {
            null
        } finally {
            reader.reset()
        }
    }

    companion object {
        /** 快递面单常见码制：国际件也有 QR / PDF417。 */
        val DEFAULT_FORMATS = listOf(
            BarcodeFormat.CODE_128,
            BarcodeFormat.CODE_39,
            BarcodeFormat.CODE_93,
            BarcodeFormat.EAN_13,
            BarcodeFormat.EAN_8,
            BarcodeFormat.ITF,
            BarcodeFormat.QR_CODE,
            BarcodeFormat.DATA_MATRIX,
        )
    }
}
