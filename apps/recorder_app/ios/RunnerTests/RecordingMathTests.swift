import XCTest
@testable import Runner

/// 录制核心纯逻辑的单元测试：不需要相机和模拟器交互。
final class RecordingMathTests: XCTestCase {

  func testVisionBoxIsFlippedForFlutterCoordinates() {
    // Vision: 原点左下；一个位于画面下半部、靠左的条码。
    let box = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
    let flipped = RecordingMath.flipVertically(box)
    XCTAssertEqual(flipped.left, 0.1, accuracy: 0.0001)
    XCTAssertEqual(flipped.right, 0.4, accuracy: 0.0001)
    // Flutter 的 top = 1 - y - height = 0.7
    XCTAssertEqual(flipped.top, 0.7, accuracy: 0.0001)
    XCTAssertEqual(flipped.bottom, 0.8, accuracy: 0.0001)
  }

  func testFlippedBoxIsClampedToUnitSquare() {
    let box = CGRect(x: -0.1, y: 0.95, width: 1.4, height: 0.2)
    let flipped = RecordingMath.flipVertically(box)
    XCTAssertGreaterThanOrEqual(flipped.left, 0)
    XCTAssertLessThanOrEqual(flipped.right, 1)
    XCTAssertGreaterThanOrEqual(flipped.top, 0)
    XCTAssertLessThanOrEqual(flipped.bottom, 1)
  }

  func testSmallBarcodeZoomsInGradually() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.1, currentZoom: 1, deviceMaxZoom: 8, autoEnabled: true, manualZoom: nil
    )
    XCTAssertEqual(target, 1.15, accuracy: 0.0001)
  }

  func testZoomIsCapped() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.05, currentZoom: 2.9, deviceMaxZoom: 8, autoEnabled: true, manualZoom: nil
    )
    XCTAssertEqual(target, RecordingMath.maxAutoZoom, accuracy: 0.0001)
    XCTAssertLessThanOrEqual(target, 3.0)
  }

  func testDeviceCapWinsWhenLower() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.05, currentZoom: 1.5, deviceMaxZoom: 1.6, autoEnabled: true, manualZoom: nil
    )
    XCTAssertEqual(target, 1.6, accuracy: 0.0001)
  }

  func testLargeBarcodeFallsBackToOneX() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.5, currentZoom: 2, deviceMaxZoom: 8, autoEnabled: true, manualZoom: nil
    )
    XCTAssertEqual(target, 1.0, accuracy: 0.0001)
  }

  /// 放大后条码会变大，若没有迟滞区间就会“放大一档 → 立刻缩回 → 再放大”，画面抖。
  func testZoomHoldsInsideHysteresisBand() {
    let width = (RecordingMath.autoZoomBarcodeWidth + RecordingMath.autoZoomReleaseWidth) / 2
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: width, currentZoom: 1.5, deviceMaxZoom: 8, autoEnabled: true, manualZoom: nil
    )
    XCTAssertEqual(target, 1.5, accuracy: 0.0001, "迟滞区间内应保持当前倍数")
  }

  func testManualZoomDisablesAutoZoom() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.05, currentZoom: 1.4, deviceMaxZoom: 8, autoEnabled: true, manualZoom: 1.4
    )
    XCTAssertEqual(target, 1.4, accuracy: 0.0001)
  }

  func testDisabledAutoZoomKeepsCurrent() {
    let target = RecordingMath.autoZoomTarget(
      barcodeWidth: 0.05, currentZoom: 1, deviceMaxZoom: 8, autoEnabled: false, manualZoom: nil
    )
    XCTAssertEqual(target, 1.0, accuracy: 0.0001)
  }

  func testWatermarkPutsTimestampFirst() {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let now = Date(timeIntervalSince1970: 0)
    let lines = RecordingMath.watermarkLines(
      now: now, businessLines: ["发货  SF123", "打包员A"], formatter: formatter
    )
    XCTAssertEqual(lines.count, 3)
    XCTAssertEqual(lines[0], formatter.string(from: now))
    XCTAssertEqual(lines[1], "发货  SF123")
    XCTAssertEqual(lines[2], "打包员A")
  }
}
