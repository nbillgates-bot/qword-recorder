import AVFoundation
import CryptoKit
import Flutter
import UIKit
import Vision

/// 录制核心（iOS）。
///
/// 与 Android 实现一一对应：预览、识别（Vision）、录制（AVAssetWriter）、
/// 水印（Core Graphics 逐帧绘制）、识别后对焦与自动变焦。
/// 通过同一套 MethodChannel / EventChannel 暴露给 Dart，业务层无需区分平台。
final class RecorderController: NSObject {
  private let messenger: FlutterBinaryMessenger
  private weak var viewController: UIViewController?

  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?

  private let session = AVCaptureSession()
  private let videoOutput = AVCaptureVideoDataOutput()
  private let sessionQueue = DispatchQueue(label: "recorder.session")
  private let analysisQueue = DispatchQueue(label: "recorder.analysis")

  private(set) var previewTextureId: Int64?
  private var textureRegistry: FlutterTextureRegistry?
  private var texture: PreviewTexture?

  private var assetWriter: AVAssetWriter?
  private var videoInput: AVAssetWriterInput?
  private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var outputURL: URL?

  private var watermarkLines: [String] = []
  private var isRecording = false
  private var debugOverlay = false
  private var autoZoomEnabled = true
  private var manualZoom: CGFloat?

  private var lastCode: String?
  private var lastCodeAt: Date = .distantPast
  private let sameCodeCooldown: TimeInterval = 1.5

  private let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f
  }()

  init(messenger: FlutterBinaryMessenger, viewController: UIViewController?, registry: FlutterTextureRegistry) {
    self.messenger = messenger
    self.viewController = viewController
    self.textureRegistry = registry
    super.init()
  }

  func attach() {
    methodChannel = FlutterMethodChannel(name: "recorder/methods", binaryMessenger: messenger)
    methodChannel?.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    eventChannel = FlutterEventChannel(name: "recorder/events", binaryMessenger: messenger)
    eventChannel?.setStreamHandler(self)
  }

  func detach() {
    stopSession()
    methodChannel?.setMethodCallHandler(nil)
    eventChannel?.setStreamHandler(nil)
  }

  // MARK: - Channel

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startPreview":
      requestPermission { [weak self] granted in
        guard granted else {
          result(FlutterError(code: "permission", message: "Camera permission denied", details: nil))
          return
        }
        self?.startSession()
        result(nil)
      }
    case "startRecording":
      let args = call.arguments as? [String: Any] ?? [:]
      startRecording(
        trackingNo: args["trackingNo"] as? String ?? "",
        lines: args["watermarkLines"] as? [String] ?? [],
        result: result
      )
    case "stopRecording":
      stopRecording(result: result)
    case "setZoom":
      let zoom = (call.arguments as? [String: Any])?["zoom"] as? Double ?? 1
      setZoom(CGFloat(zoom))
      result(nil)
    case "setDebugOverlay":
      debugOverlay = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
      result(nil)
    case "setAutoZoom":
      autoZoomEnabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? true
      result(nil)
    case "injectFrame":
      injectFrame(call: call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Session

  private func requestPermission(_ completion: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      completion(true)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async { completion(granted) }
      }
    default:
      completion(false)
    }
  }

  private func startSession() {
    sessionQueue.async { [weak self] in
      guard let self, self.session.inputs.isEmpty else { return }
      self.session.beginConfiguration()
      self.session.sessionPreset = .hd1280x720

      guard let device = AVCaptureDevice.default(
        .builtInWideAngleCamera, for: .video, position: .back
      ) ?? AVCaptureDevice.default(for: .video),
        let input = try? AVCaptureDeviceInput(device: device),
        self.session.canAddInput(input)
      else {
        self.session.commitConfiguration()
        self.sendError("No camera available")
        return
      }
      self.session.addInput(input)
      self.configureFocus(device)

      self.videoOutput.alwaysDiscardsLateVideoFrames = true
      self.videoOutput.videoSettings = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      ]
      self.videoOutput.setSampleBufferDelegate(self, queue: self.analysisQueue)
      if self.session.canAddOutput(self.videoOutput) {
        self.session.addOutput(self.videoOutput)
      }

      self.session.commitConfiguration()
      self.session.startRunning()

      DispatchQueue.main.async {
        let tex = PreviewTexture()
        self.texture = tex
        self.previewTextureId = self.textureRegistry?.register(tex)
      }
    }
  }

  private func stopSession() {
    sessionQueue.async { [weak self] in
      guard let self else { return }
      if self.session.isRunning { self.session.stopRunning() }
      self.session.beginConfiguration()
      for input in self.session.inputs { self.session.removeInput(input) }
      for output in self.session.outputs { self.session.removeOutput(output) }
      self.session.commitConfiguration()
    }
  }

  private func configureFocus(_ device: AVCaptureDevice) {
    do {
      try device.lockForConfiguration()
      if device.isFocusModeSupported(.continuousAutoFocus) {
        device.focusMode = .continuousAutoFocus
      }
      if device.isExposureModeSupported(.continuousAutoExposure) {
        device.exposureMode = .continuousAutoExposure
      }
      device.unlockForConfiguration()
    } catch {
      NSLog("configureFocus failed: \(error)")
    }
  }

  private func setZoom(_ zoom: CGFloat) {
    manualZoom = zoom
    sessionQueue.async { [weak self] in
      guard let device = self?.videoDevice else { return }
      do {
        try device.lockForConfiguration()
        device.videoZoomFactor = max(
          device.minAvailableVideoZoomFactor,
          min(zoom, device.maxAvailableVideoZoomFactor)
        )
        device.unlockForConfiguration()
      } catch {
        NSLog("setZoom failed: \(error)")
      }
    }
  }

  private var videoDevice: AVCaptureDevice? {
    session.inputs.compactMap { ($0 as? AVCaptureDeviceInput)?.device }.first
  }

  // MARK: - Recording

  private func startRecording(trackingNo: String, lines: [String], result: @escaping FlutterResult) {
    guard !isRecording else {
      result(FlutterError(code: "state", message: "already recording", details: nil))
      return
    }
    let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("recordings", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let safe = trackingNo.replacingOccurrences(
      of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression
    )
    let url = dir.appendingPathComponent("\(safe)_\(Int(Date().timeIntervalSince1970)).mp4")

    guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else {
      result(FlutterError(code: "io", message: "cannot create writer", details: nil))
      return
    }
    let width = 1280
    let height = 720
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
    ])
    input.expectsMediaDataInRealTime = true
    if writer.canAdd(input) { writer.add(input) }
    pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ]
    )
    guard writer.startWriting() else {
      result(FlutterError(code: "io", message: "writer start failed", details: nil))
      return
    }
    writer.startSession(atSourceTime: .zero)

    assetWriter = writer
    videoInput = input
    outputURL = url
    watermarkLines = lines
    isRecording = true
    result(nil)
    eventSink?(["type": "state", "status": "recording"])
  }

  private func stopRecording(result: @escaping FlutterResult) {
    guard isRecording, let writer = assetWriter, let url = outputURL else {
      result(FlutterError(code: "state", message: "not recording", details: nil))
      return
    }
    isRecording = false
    watermarkLines = []
    videoInput?.markAsFinished()
    writer.finishWriting { [weak self] in
      guard let self else { return }
      let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
      let hash = (try? Data(contentsOf: url)).map { SHA256.hash($0) } ?? ""
      self.assetWriter = nil
      self.videoInput = nil
      self.pixelBufferAdaptor = nil
      DispatchQueue.main.async {
        result([
          "segmentPaths": [url.path],
          "segmentHashes": [hash],
          "sizeBytes": size,
        ])
        self.eventSink?(["type": "state", "status": "previewing"])
      }
    }
  }

  // MARK: - Debug injection

  /// 调试注入：把一张图片按分析帧处理，验证“识别 → 开录 → 切单”。
  /// 与 Android 同名同语义，便于两端共用一套测试流程。
  private func injectFrame(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard debugOverlay else {
      result(FlutterError(code: "debug", message: "debug overlay is off", details: nil))
      return
    }
    guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String,
          let image = UIImage(contentsOfFile: path),
          let cg = image.cgImage
    else {
      result(FlutterError(code: "io", message: "cannot load image", details: nil))
      return
    }
    detectBarcode(in: cg)
    result(nil)
  }

  // MARK: - Barcode

  private func detectBarcode(in pixelBuffer: CVPixelBuffer) {
    let request = makeBarcodeRequest()
    let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
    try? handler.perform([request])
    handle(result: request.results?.first)
  }

  private func detectBarcode(in cgImage: CGImage) {
    let request = makeBarcodeRequest()
    let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
    try? handler.perform([request])
    handle(result: request.results?.first)
  }

  private func makeBarcodeRequest() -> VNDetectBarcodesRequest {
    let request = VNDetectBarcodesRequest()
    request.symbologies = [.code128, .code39, .code93, .ean13, .ean8, .qr, .dataMatrix, .itf14]
    return request
  }

  private func handle(result observation: VNBarcodeObservation?) {
    guard let observation, let payload = observation.payloadStringValue else { return }
    let code = payload.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !code.isEmpty else { return }
    let now = Date()
    if code == lastCode, now.timeIntervalSince(lastCodeAt) < sameCodeCooldown { return }
    lastCode = code
    lastCodeAt = now

    focusAndZoom(on: observation.boundingBox)

    if debugOverlay {
      let zoom = currentZoom()
      let f = RecordingMath.flipVertically(observation.boundingBox)
      DispatchQueue.main.async {
        self.eventSink?([
          "type": "barcodeBox",
          "left": f.left,
          "top": f.top,
          "right": f.right,
          "bottom": f.bottom,
          "zoom": Double(zoom),
        ])
      }
    }
    DispatchQueue.main.async {
      self.eventSink?(["type": "scan", "raw": code, "source": "camera"])
    }
  }

  /// 把对焦点移到条码中心；条码过小时按步进自动放大。判定规则见 RecordingMath。
  private func focusAndZoom(on boundingBox: CGRect) {
    sessionQueue.async { [weak self] in
      guard let self, let device = self.videoDevice else { return }
      let cx = boundingBox.midX
      let cy = 1 - boundingBox.midY
      do {
        try device.lockForConfiguration()
        if device.isFocusPointOfInterestSupported {
          device.focusPointOfInterest = CGPoint(x: cx, y: cy)
          device.focusMode = .autoFocus
        }
        if device.isExposurePointOfInterestSupported {
          device.exposurePointOfInterest = CGPoint(x: cx, y: cy)
          device.exposureMode = .autoExpose
        }
        let target = RecordingMath.autoZoomTarget(
          barcodeWidth: boundingBox.width,
          currentZoom: device.videoZoomFactor,
          deviceMaxZoom: device.maxAvailableVideoZoomFactor,
          autoEnabled: self.autoZoomEnabled,
          manualZoom: self.manualZoom
        )
        if abs(target - device.videoZoomFactor) > 0.01 {
          device.videoZoomFactor = target
        }
        device.unlockForConfiguration()
      } catch {
        NSLog("focusAndZoom failed: \(error)")
      }
    }
  }

  private func currentZoom() -> CGFloat { videoDevice?.videoZoomFactor ?? 1 }

  private func sendError(_ message: String) {
    DispatchQueue.main.async {
      self.eventSink?(["type": "state", "status": "error", "message": message])
    }
  }
}

// MARK: - Video frames

extension RecorderController: AVCaptureVideoDataOutputSampleBufferDelegate {
  func captureOutput(
    _ output: AVCaptureOutput,
    didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

    if isRecording, let adaptor = pixelBufferAdaptor, let writer = assetWriter,
       let input = videoInput, input.isReadyForMoreMediaData, writer.status == .writing {
      let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
      if let overlaid = overlay(pixelBuffer: pixelBuffer) {
        adaptor.append(overlaid, withPresentationTime: time)
      }
    } else {
      // 不在录制时才做识别，避免和编码抢 CPU。
      detectBarcode(in: pixelBuffer)
    }
  }

  /// 把水印烧进画面：时间、模式+单号、打包员。文字规则见 RecordingMath。
  private func overlay(pixelBuffer: CVPixelBuffer) -> CVPixelBuffer? {
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)
    var output: CVPixelBuffer?
    let attrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ]
    CVPixelBufferCreate(
      kCFAllocatorDefault, width, height,
      kCVPixelFormatType_32BGRA, attrs as CFDictionary, &output
    )
    guard let out = output,
          let src = CIImage(cvPixelBuffer: pixelBuffer).cgImage,
          let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(out),
            width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(out),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          )
    else { return pixelBuffer }

    ctx.draw(src, in: CGRect(x: 0, y: 0, width: width, height: height))
    let lines = RecordingMath.watermarkLines(
      now: Date(), businessLines: watermarkLines, formatter: timeFormatter
    )
    let fontSize = CGFloat(height) * 0.028
    let attrsText: [NSAttributedString.Key: Any] = [
      .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold),
      .foregroundColor: UIColor.white,
    ]
    UIGraphicsPushContext(ctx)
    var y = CGFloat(height) * 0.06
    for line in lines.reversed() {
      let str = NSAttributedString(string: line, attributes: attrsText)
      let size = str.size()
      str.draw(at: CGPoint(x: CGFloat(width) * 0.03, y: y))
      y += size.height * 1.3
    }
    UIGraphicsPopContext()
    return out
  }
}

// MARK: - Events

extension RecorderController: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = eventSink
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}

// MARK: - Preview texture

/// 相机画面转 Flutter 纹理。未接入相机时返回空帧，预览区显示占位。
final class PreviewTexture: NSObject, FlutterTexture {
  private var latestBuffer: CVPixelBuffer?

  func update(_ buffer: CVPixelBuffer) {
    latestBuffer = buffer
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    guard let buffer = latestBuffer else { return nil }
    return Unmanaged.passRetained(buffer)
  }
}

// MARK: - SHA-256

enum SHA256 {
  static func hash(_ data: Data) -> String {
    CryptoKit.SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
}
