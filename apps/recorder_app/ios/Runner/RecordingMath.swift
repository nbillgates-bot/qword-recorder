import CoreGraphics
import Foundation

/// 录制核心的纯逻辑：不依赖相机、UI 和通道，方便单元测试。
/// 与 Android 侧 BarcodeReader / RecorderController 中的同名计算保持一致。
enum RecordingMath {

  /// 条码在画面中的宽度低于该比例时触发自动放大。
  static let autoZoomBarcodeWidth: CGFloat = 0.22

  /// 条码大到该比例才缩回广角。与放大阈值之间留出这段迟滞，
  /// 否则放大一档就超过阈值、立刻又缩回，画面每秒来回跳好几次。
  static let autoZoomReleaseWidth: CGFloat = 0.42

  /// 条码检测到了但读不出内容时的目标宽度。
  /// 检测框只说明“这里有条形码”，不代表解码器读得出来；
  /// 实测条码要占画面接近一半才稳定解码，所以这一档要求更高。
  static let decodableZoomWidth: CGFloat = 0.60

  /// 自动变焦上限，避免数码变焦把画面放大成马赛克。
  static let maxAutoZoom: CGFloat = 3.0

  /// 单次自动放大的步进倍数：小幅调整，画面不跳。
  static let autoZoomStep: CGFloat = 1.15

  /// 多久没识别到面单就把画面缩回 1x。换下一件货时不至于还卡在放大状态。
  static let zoomIdleReset: TimeInterval = 2.5

  /// 把 Vision 的归一化框（原点左下）转成 Flutter 的坐标（原点左上）。
  /// 返回 (left, top, right, bottom)，取值均在 0~1。
  static func flipVertically(_ box: CGRect) -> (left: Double, top: Double, right: Double, bottom: Double) {
    let left = Double(box.origin.x).clampedToUnit()
    let right = Double(box.origin.x + box.width).clampedToUnit()
    let top = Double(1 - box.origin.y - box.height).clampedToUnit()
    let bottom = Double(1 - box.origin.y).clampedToUnit()
    return (left, top, right, bottom)
  }

  /// 计算自动变焦后的目标倍数。
  /// - 条码太小时按步进放大，但不超过设备上限和自动上限；
  /// - 条码足够大且当前有放大时回落到 1x；
  /// - 介于两个阈值之间保持不动（迟滞区间），避免画面抖动；
  /// - 手动变焦优先，自动逻辑不覆盖。
  static func autoZoomTarget(
    barcodeWidth: CGFloat,
    currentZoom: CGFloat,
    deviceMaxZoom: CGFloat,
    autoEnabled: Bool,
    manualZoom: CGFloat?,
    requireDecodableSize: Bool = false
  ) -> CGFloat {
    guard autoEnabled, manualZoom == nil else { return currentZoom }
    let cap = min(deviceMaxZoom, maxAutoZoom)

    // 检测到条码但读不出内容：一路放大到条码足够大为止。
    // 这是解决“必须把手机贴到面单上才认得出来”的关键。
    if requireDecodableSize {
      if barcodeWidth < decodableZoomWidth {
        // 步进放大比普通模式更激进：一帧走 1.35 倍，几帧内就能放大到可读。
        return min(cap, currentZoom * 1.35)
      }
      return currentZoom
    }

    if barcodeWidth < autoZoomBarcodeWidth {
      return min(cap, currentZoom * autoZoomStep)
    }
    if barcodeWidth >= autoZoomReleaseWidth, currentZoom > 1.01 {
      return 1
    }
    return currentZoom
  }

  /// 水印文字：第一行时间，其后是业务行（类型+单号、打包员）。
  /// 预览与烧录共用这一份，保证所见即所得。
  static func watermarkLines(now: Date, businessLines: [String], formatter: DateFormatter) -> [String] {
    [formatter.string(from: now)] + businessLines
  }
}

private extension Double {
  func clampedToUnit() -> Double { Swift.min(1, Swift.max(0, self)) }
}
