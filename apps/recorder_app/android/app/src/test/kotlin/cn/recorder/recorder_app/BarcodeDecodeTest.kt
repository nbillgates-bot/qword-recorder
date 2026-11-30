package cn.recorder.recorder_app

import cn.recorder.recorder_app.recorder.BarcodeReader
import com.google.zxing.BarcodeFormat
import com.google.zxing.MultiFormatWriter
import com.google.zxing.common.BitMatrix
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 条码识别单元测试：不需要相机。
 *
 * 用 ZXing 自己生成条码图片，再按 ZXing 期望的灰度格式喂给 BarcodeReader，
 * 验证识别链路正确。真实面单的识别率由后续的样张基准测试覆盖。
 */
class BarcodeDecodeTest {

    private val reader = BarcodeReader()

    private fun encode(text: String, format: BarcodeFormat, width: Int = 640, height: Int = 240): BitMatrix =
        MultiFormatWriter().encode(text, format, width, height)

    /** BitMatrix → 灰度亮度平面：黑条 0，白底 255。 */
    private fun toGray(matrix: BitMatrix): ByteArray {
        val out = ByteArray(matrix.width * matrix.height)
        for (y in 0 until matrix.height) {
            for (x in 0 until matrix.width) {
                out[y * matrix.width + x] = if (matrix[x, y]) 0 else 255.toByte()
            }
        }
        return out
    }

    private fun decode(text: String, format: BarcodeFormat = BarcodeFormat.CODE_128): String? {
        val matrix = encode(text, format)
        return reader.decodeGray(toGray(matrix), matrix.width, matrix.height)?.text
    }

    @Test
    fun decodesCode128TrackingNumber() {
        assertEquals("SF1458823190021", decode("SF1458823190021"))
    }

    @Test
    fun decodesAnotherCarrierNumber() {
        assertEquals("YT7710293845512", decode("YT7710293845512"))
    }

    @Test
    fun decodesCode39() {
        assertEquals("JT0098123377410", decode("JT0098123377410", BarcodeFormat.CODE_39))
    }

    @Test
    fun returnsPointsForFocusAndZoom() {
        val matrix = encode("SF1458823190021", BarcodeFormat.CODE_128)
        val read = reader.decodeGray(toGray(matrix), matrix.width, matrix.height)
        assert(read != null)
        assert(read!!.points != null && read.points!!.isNotEmpty()) {
            "识别结果应包含角点，用于自动对焦与自动放大"
        }
    }

    @Test
    fun blankImageReturnsNull() {
        assertNull(reader.decodeGray(ByteArray(640 * 240) { 255.toByte() }, 640, 240))
    }

    @Test
    fun malformedBufferReturnsNull() {
        assertNull(reader.decodeGray(ByteArray(10), 640, 240))
    }
}
