import AVFoundation
import CoreImage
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

  /// 最近一次识别到任何面单（含冷却期内的重复帧），空闲回落用它判断。
  private var lastBarcodeAt: Date = .distantPast
  private let sameCodeCooldown: TimeInterval = 1.5

  /// 录制中也要持续识别面单，用于自动切单，所以识别与编码必须错开：
  /// 每隔几帧做一次 Vision 识别，其余帧只编码，避免抢 CPU 掉帧。
  private var frameTick = 0
  private let analyzeEveryFrames = 4

  /// 录制的起始时间戳。AVAssetWriter 的时间轴必须从这个时刻开始，
  /// 之前用 .zero 会让视频时间轴整体前移，播放器里前面一大段是空白。
  private var recordingStartTime: CMTime?

  /// 首帧的真实尺寸。writer 按它创建，之后每帧都必须同尺寸。
  private var firstFrameSize: CGSize?

  /// writer 创建失败的原因。非空时 stopRecording 直接报错，不产出空文件。
  private var writerError: Error?

  /// 每帧复用，CIContext 创建开销大，逐帧 new 会拖垮帧率。
  private static let ciContext = CIContext(options: [.cacheIntermediates: false])

  /// 旋转后的帧缓冲，逐帧复用。4K BGRA 一帧 33MB，每秒新建 30 次会造成明显
  /// 的内存抖动，手机上能直接看到掉帧。
  private var portraitBuffer: CVPixelBuffer?

  /// 写进视频文件的长边像素。由设置页的 720P/1080P 决定，开录时设置。
  ///
  /// 采集用 4K（为了远处条码有足够像素可解），但落盘不必是 4K：
  /// 4K 一分钟约 350MB，仓库连录几小时就撑爆手机。
  private var recordLongEdge: Double = 1920

  /// 手电筒当前状态，供 Dart 侧查询。
  private var torchOn = false

  /// 最近一次检测到的条码框（不论是否读出内容）。
  private var lastBarcodeBox: CGRect?

  /// 送给 Vision 的图像方向。
  ///
  /// 固定为 .up，不再靠"哪个方向碰巧识别成功"去猜。原因是猜错的代价极大：
  /// 缓冲区本身已经是竖屏正向（水印直接画进这块内存，字是正的，说明它就是正的），
  /// 一旦某次用 .right 碰巧出了结果就把方向钉死，之后每一帧都把正向图当成
  /// 转了 90° 的图交给 Vision —— 横条码被再次旋转，检测率骤降，
  /// 而且返回的坐标是旋转后坐标系的，画出来的框会落在完全错误的位置。
  ///
  /// 如果将来某台设备上又出现识别不出，先看诊断里的"框"百分比是不是合理，
  /// 不要再用"两个方向都试"的办法绕过。
  private let analysisOrientation: CGImagePropertyOrientation = .up

  /// 连续多少帧连条码框都没检测到。用于触发软件放大重试。
  private var framesWithoutBarcode = 0

  /// 当前软件放大倍数。只用于裁切识别图，**不影响录制画面**。
  private var lastSoftwareZoom: CGFloat = 1

  /// 自上次主动对焦以来过了多少帧。每隔一段时间重新对一次画面中心。
  private var framesSinceFocus = 0

  /// 水印文字图缓存。按秒缓存：时间戳每秒才变一次，同一秒内复用同一张图，
  /// 避免每帧都排版一次文字（30fps 下这是明显开销）。
  private var watermarkCache: (second: Int, image: CIImage)?

  /// 改水印文字时同时清缓存，否则单号换了画面还是上一单的字。
  private func updateWatermarkLines(_ lines: [String]) {
    watermarkLines = lines
    watermarkCache = nil
  }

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
        // 必须等会话真正跑起来、纹理已注册之后再回调，
        // 否则 Dart 侧紧接着拿纹理 ID 会拿到 -1，预览区就一直是黑的。
        self?.startSession { result(nil) }
      }
    case "startRecording":
      let args = call.arguments as? [String: Any] ?? [:]
      startRecording(
        trackingNo: args["trackingNo"] as? String ?? "",
        lines: args["watermarkLines"] as? [String] ?? [],
        // 设置页的 720P/1080P 之前发到原生侧就被丢掉了，Swift 一次都没读过，
        // 这个开关一直是摆设。现在接上：它只决定落盘长边。
        quality: args["quality"] as? String ?? "p1080",
        result: result
      )
    case "stopRecording":
      stopRecording(result: result)
    case "setWatermark":
      // 先开录后识别：开录时可能还不知道单号，识别到之后再改烧进画面的文字。
      let lines = (call.arguments as? [String: Any])?["watermarkLines"] as? [String] ?? []
      updateWatermarkLines(lines)
      result(nil)
    case "availableLenses":
      result(RecorderController.availableLenses())
    case "setZoomFactor":
      let f = (call.arguments as? [String: Any])?["factor"] as? Double ?? 1
      self.applyManualZoom(CGFloat(f))
      result(nil)
    case "zoomRange":
      let d = self.videoDevice
      result([
        "min": Double(d?.minAvailableVideoZoomFactor ?? 1),
        "max": Double(d?.maxAvailableVideoZoomFactor ?? 1),
      ])
    case "setLens":
      let lens = (call.arguments as? [String: Any])?["lens"] as? String ?? "wide"
      result(self.setLens(lens))
    case "flipCamera":
      result(self.flipCamera())
    case "setTorch":
      let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
      let actual = self.setTorch(on)
      result(actual)
    case "toggleTorch":
      let actual = self.setTorch(!self.torchOn)
      result(actual)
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

  private func startSession(completion: @escaping () -> Void = {}) {
    sessionQueue.async { [weak self] in
      guard let self else { return }
      // 已经在跑就直接返回；纹理可用之前也要等它注册好再回调。
      guard self.session.inputs.isEmpty else {
        DispatchQueue.main.async {
          self.registerTextureIfNeeded()
          completion()
        }
        return
      }
      self.session.beginConfiguration()
      // 用 4K 采集：条码识别失败的根因是**像素不够**，不是放大倍数不够。
      //
      // 远处的面单在 1080p 画面里只有 100 来像素宽，Code128 编码一个 15 位单号
      // 需要约 150 个模块，等于不足 1 像素/模块，而解码至少要 2~3 像素/模块。
      // 软件裁切放大不会凭空增加像素，只是把小图拉糊，所以之前怎么调参数都没用。
      // 4K 的像素数是 1080p 的 4 倍（线性 2 倍），正好补上这个缺口。
      //
      // 注意：4K 只用于**采集和分析**。录制和预览都会缩到 1080p，
      // 否则一分钟录制约 350MB，一个仓库一天就撑爆存储，而且完全没必要——
      // 证据视频看的是打包过程，1080p 足够。
      if self.session.canSetSessionPreset(.hd4K3840x2160) {
        self.session.sessionPreset = .hd4K3840x2160
      } else if self.session.canSetSessionPreset(.hd1920x1080) {
        self.session.sessionPreset = .hd1920x1080
      }

      guard let device = RecorderController.pickDevice(),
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
      // 明确要 BGRA：后续要给帧画水印、要转 Flutter 纹理，都必须能直接读写像素。
      self.videoOutput.videoSettings = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      ]
      self.videoOutput.setSampleBufferDelegate(self, queue: self.analysisQueue)
      if self.session.canAddOutput(self.videoOutput) {
        self.session.addOutput(self.videoOutput)
      }

      self.session.commitConfiguration()
      self.session.startRunning()

      // 旋转必须在会话跑起来、连接建立之后设置，否则拿不到 connection。
      self.updateVideoRotation()

      DispatchQueue.main.async {
        self.registerTextureIfNeeded()
        completion()
      }
    }
  }

  /// 选相机设备。
  ///
  /// 面单要贴得很近拍条码，两件事决定成败：
  /// 1. 支持微距：iPhone 13 Pro 起的自动微距/超广角才拍得清近处的小条码，
  ///    普通广角镜头在近处根本合不了焦，识别率会低得离谱。
  /// 2. 连续自动对焦：面单会一直动，单次对焦锁定后就再也不管了。
  /// 优先选能自动切镜头的虚拟设备，它会在广角和超广角之间自己选。
  /// 启动时用哪颗镜头。
  ///
  /// **必须用物理广角**，不能用三摄/双广角虚拟设备。原因是虚拟设备的
  /// videoZoomFactor = 1.0 对应的是**最广的那颗（超广角）**，不是广角——
  /// SDK 头文件 AVCaptureDevice.h 的 virtualDeviceSwitchOverVideoZoomFactors
  /// 写得很明确：数组里每个值都是"切换到下一颗部件的 zoom 阈值"，
  /// 也就是说 1.0 落在第一段，用的是第一颗（最短焦）镜头。
  ///
  /// 实际表现就是：一进录制页看到的是超广角视角（画面宽、物体小），
  /// 点一下「广角」按钮切到物理广角镜头，视角才变正常、才识别得出来。
  /// 用户反馈的"默认打开的角度不对、识别不出来"就是这个。
  ///
  /// 现在默认值和「广角」按钮选的是同一颗设备，两边视角完全一致。
  private static func pickDevice() -> AVCaptureDevice? {
    if let wide = AVCaptureDevice.default(
      .builtInWideAngleCamera, for: .video, position: .back
    ) {
      return wide
    }
    return AVCaptureDevice.default(for: .video)
  }

  /// 把传感器方向的帧转成竖屏正向。
  ///
  /// 传感器按横屏出图（宽 > 高），竖着拿手机时必须转 90°。
  ///
  /// 用软件旋转而不是 connection.videoRotationAngle，是因为后者在切换 input
  /// 之后的行为不确定：可能不生效、可能只对某一路输出生效，而且不报错。
  /// 自己转像素，结果和缓冲区内容严格一致。
  ///
  /// 前后摄像头用同一套变换，不做镜像：镜像是给自拍预览看的，会让画面里的
  /// 文字左右反过来——面单上的单号一旦被镜像，这段录像作为证据就等于废了。
  ///
  /// 复用同一块输出缓冲区：4K BGRA 一帧 33MB，每秒新建 30 次会造成明显的内存抖动。
  private func rotatedToPortrait(_ buffer: CVPixelBuffer) -> CVPixelBuffer {
    let srcWidth = CVPixelBufferGetWidth(buffer)
    let srcHeight = CVPixelBufferGetHeight(buffer)
    // 已经是竖屏（高 ≥ 宽）说明不需要转，原样返回。
    guard srcWidth > srcHeight else { return buffer }

    let width = srcHeight
    let height = srcWidth

    if portraitBuffer == nil
      || CVPixelBufferGetWidth(portraitBuffer!) != width
      || CVPixelBufferGetHeight(portraitBuffer!) != height {
      let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:] as CFDictionary,
      ]
      var created: CVPixelBuffer?
      guard CVPixelBufferCreate(
        kCFAllocatorDefault, width, height,
        kCVPixelFormatType_32BGRA, attrs as CFDictionary, &created
      ) == kCVReturnSuccess else { return buffer }
      portraitBuffer = created
    }
    guard let out = portraitBuffer else { return buffer }

    // CIImage 原点在左下（y 向上）。传感器帧是横屏，竖着拿手机时要让画面
    // 顺时针转 90° 才正：原来在左上角的内容转到右上角。
    // 顺时针在 y 向上的坐标系里是负角度。
    //
    // 这里只做旋转、不做平移，靠下面的 extent 归零把画面挪回原点。
    // 原因是 CGAffineTransform 的 translatedBy 是"先平移后旋转"（前置），
    // 手算平移量极易出错——之前正是平移写错，画面整个被推到可见区域之外，
    // render 什么都没画，复用的缓冲区一直留着上一帧，看起来像"卡住的正常画面"。
    // 归零 extent 对任何旋转角度都成立，不会再有这种错位。
    let transform = CGAffineTransform(rotationAngle: -.pi / 2)

    let rotated = CIImage(cvPixelBuffer: buffer).transformed(by: transform)
    let frame = rotated.transformed(
      by: CGAffineTransform(
        translationX: -rotated.extent.origin.x,
        y: -rotated.extent.origin.y
      )
    )

    // 尺寸对不上说明旋转结果不是预想的竖屏（比如源帧本来就不是横屏），
    // 这时候原样返回横屏帧，至少画面是真的，不是一块残留的旧画面。
    guard Int(frame.extent.width) == width,
          Int(frame.extent.height) == height else {
      NSLog("rotatedToPortrait size mismatch: \(frame.extent) expected \(width)x\(height)")
      return buffer
    }

    Self.ciContext.render(
      frame, to: out,
      bounds: CGRect(x: 0, y: 0, width: width, height: height),
      colorSpace: CGColorSpaceCreateDeviceRGB()
    )
    return out
  }

  /// 把预览和录制的画面转正。
  ///
  /// 现在旋转在 `rotatedToPortrait` 里按帧完成，这里把连接层的旋转关掉——
  /// 两边同时开会转两次（90 + 90 = 180），画面反而倒过来。
  private func updateVideoRotation() {
    guard let connection = videoOutput.connection(with: .video) else { return }
    #if compiler(>=5.9)
      if #available(iOS 17.0, *) {
        connection.videoRotationAngle = 0
        return
      }
    #endif
    if connection.isVideoOrientationSupported {
      connection.videoOrientation = .landscapeRight
    }
  }

  /// 纹理只注册一次。重复注册会让 Dart 侧拿到新旧两个 ID，画面闪一下又变黑。
  private func registerTextureIfNeeded() {
    guard previewTextureId == nil else { return }
    let tex = PreviewTexture()
    texture = tex
    previewTextureId = textureRegistry?.register(tex)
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
      // 不要设 .near。之前锁死近距对焦，结果面单拿远一点就再也合不上焦。
      // 默认的 .none 让相机在整个对焦范围内自己找，近距离交给下面的自动切镜头。
      if device.isAutoFocusRangeRestrictionSupported {
        device.autoFocusRangeRestriction = .none
      }
      if device.isExposureModeSupported(.continuousAutoExposure) {
        device.exposureMode = .continuousAutoExposure
      }
      device.unlockForConfiguration()
    } catch {
      NSLog("configureFocus failed: \(error)")
    }
    enableAutoMacroSwitching(device)
  }
  /// 强制对画面中心做一次对焦。
  ///
  /// 关键点：这一步不能等“识别到条码”才做。之前只在 handle(barcode) 里触发，
  /// 于是成了死循环——对不上焦就识别不到，识别不到就不去对焦，面单永远拍不清。
  /// 现在改成周期性主动对焦，画面中心附近的东西先对上焦，条码才识别得出来。
  /// 强制对画面中心做一次对焦。**只在还没找到任何目标时**才该调用。
  ///
  /// 这里有个曾经把识别卡死的问题：这个函数每隔十几帧就被调用一次，
  /// 每次都把焦点拽回画面正中心。而面单基本不在正中（手持时往往偏上或偏下），
  /// 于是 focusOnly 刚把焦点移到条码上，0.4 秒后又被拽回中心，画面一直是糊的，
  /// 条码永远解不出来。真机截图里"条码占 39% 宽度、肉眼清晰、整张图糊"
  /// 就是这个症状。
  ///
  /// 现在只在完全没有目标时才回中心（由调用方判断），并且不覆盖已有的对焦点。
  private func focusCenter() {
    guard Date().timeIntervalSince(lastBarcodeAt) > 2.0 else { return }
    sessionQueue.async { [weak self] in
      guard let self, let device = self.videoDevice else { return }
      do {
        try device.lockForConfiguration()
        if device.isFocusPointOfInterestSupported {
          device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
        }
        if device.isFocusModeSupported(.continuousAutoFocus) {
          device.focusMode = .continuousAutoFocus
        }
        // 让设备自己决定焦点，别停在锁死的 .autoFocus 上。
        if device.isExposurePointOfInterestSupported {
          device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
          if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
          }
        }
        device.unlockForConfiguration()
      } catch {
        NSLog("focusCenter failed: \(error)")
      }
    }
  }

  /// 手电筒开关。返回切换后的状态。
  private func setTorch(_ enabled: Bool) -> Bool {
    guard let device = videoDevice, device.hasTorch, device.isTorchAvailable else {
      return false
    }
    do {
      try device.lockForConfiguration()
      device.torchMode = enabled ? .on : .off
      device.unlockForConfiguration()
      torchOn = enabled
      return enabled
    } catch {
      NSLog("setTorch failed: \(error)")
      return torchOn
    }
  }

  /// 允许虚拟相机自动切到超广角拍近处。
  ///
  /// AVFoundation 没有“开微距”开关，近处能对焦靠的是虚拟设备在广角和超广角
  /// 之间自动切换，对应 API 是 primaryConstituentDeviceSwitchingBehavior。
  /// 注意：判断是否支持不能查什么 isXxxSupported 属性（不存在），
  /// 只能读 current 值看它是不是 .unsupported——SDK 里明确写了
  /// “Devices that do not support constituent device switching return ...Unsupported”。
  private func enableAutoMacroSwitching(_ device: AVCaptureDevice) {
    guard #available(iOS 15.0, *) else { return }
    guard device.primaryConstituentDeviceSwitchingBehavior != .unsupported else { return }
    do {
      try device.lockForConfiguration()
      device.setPrimaryConstituentDeviceSwitchingBehavior(
        .auto,
        restrictedSwitchingBehaviorConditions: []
      )
      device.unlockForConfiguration()
    } catch {
      NSLog("enableAutoMacroSwitching failed: \(error)")
    }
  }

  private func setZoom(_ zoom: CGFloat) {
    manualZoom = zoom
    sessionQueue.async { [weak self] in
      guard let self, let device = self.videoDevice else { return }
      self.applyZoom(device, to: zoom)
    }
  }

  private var videoDevice: AVCaptureDevice? {
    session.inputs.compactMap { ($0 as? AVCaptureDeviceInput)?.device }.first
  }

  /// 这台设备支持哪些焦段。
  ///
  /// 不同 iPhone 镜头配置差异很大：SE 和标准版只有广角，Pro 才有超广角和长焦。
  /// 界面按这个结果决定显示哪几个预设按钮，不支持的直接不显示，
  /// 而不是给一个按下去没反应的按钮。
  private static func availableLenses() -> [String] {
    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: [
        .builtInUltraWideCamera,
        .builtInWideAngleCamera,
        .builtInTelephotoCamera,
      ],
      mediaType: .video,
      position: .back
    )
    let types = Set(discovery.devices.map { $0.deviceType })
    var result: [String] = []
    if types.contains(.builtInUltraWideCamera) { result.append("ultraWide") }
    if types.contains(.builtInWideAngleCamera) { result.append("wide") }
    if types.contains(.builtInTelephotoCamera) { result.append("telephoto") }
    return result
  }

  /// 切换焦段。这是用户主动选择，**会**改变录制画面。
  ///
  /// 关键点：当前用的是虚拟设备（triple / dualWide），它的
  /// minAvailableVideoZoomFactor 是 1.0，根本不允许 0.5x。
  /// 超广角不是靠 zoom 切过去的，而是虚拟设备内部的一个组成部分。
  /// 所以这里分两条路：
  /// - 有该镜头的物理设备 → 直接换 input；
  /// - 虚拟设备 → 用 zoom factor 在它支持的范围内推。
  private func setLens(_ lens: String) -> Bool {
    guard let current = videoDevice else { return false }

    // 优先换物理镜头。超广角 0.5x 在虚拟设备上做不到，必须换成物理超广角。
    if let physical = Self.physicalDevice(for: lens) {
      if switchToDevice(physical) {
        // 关键：换完设备必须把 zoom 复位到 1.0。
        // 长焦镜头本身就是 2x/3x 光学倍率，如果还叠着之前的 videoZoomFactor，
        // 等于在长焦上再数码放大——画面必然糊。超广角同理，放大后画面更差。
        manualZoom = 1.0
        applyZoom(physical, to: 1.0)
        NSLog(
          "lens \(lens) -> physical \(physical.deviceType.rawValue),"
            + " zoom reset to 1.0 (range "
            + "\(physical.minAvailableVideoZoomFactor)"
            + "..\(physical.maxAvailableVideoZoomFactor))"
        )
        return true
      }
    }

    // 找不到物理设备时退回 zoom factor（广角/长焦通常可以）。
    let factor: CGFloat
    switch lens {
    case "ultraWide": factor = 0.5
    case "wide": factor = 1.0
    case "telephoto": factor = 2.0
    default: return false
    }
    guard factor >= current.minAvailableVideoZoomFactor,
          factor <= current.maxAvailableVideoZoomFactor else {
      NSLog(
        "lens \(lens) unsupported: want \(factor), "
          + "device range \(current.minAvailableVideoZoomFactor)"
          + "..\(current.maxAvailableVideoZoomFactor)"
      )
      return false
    }
    manualZoom = factor
    applyZoom(current, to: factor)
    NSLog("lens \(lens) -> zoom \(factor)")
    return true
  }

  /// 手势缩放：用户双指捏合时按倍数设置。
  ///
  /// 注意这里固定 manualZoom，避免自动逻辑（识别）把用户捏出来的倍数改掉。
  private func applyManualZoom(_ factor: CGFloat) {
    guard let device = videoDevice else { return }
    let clamped = max(
      device.minAvailableVideoZoomFactor,
      min(factor, device.maxAvailableVideoZoomFactor)
    )
    manualZoom = clamped
    applyZoom(device, to: clamped)
  }

  /// 找指定焦段对应的物理镜头。虚拟设备不能按 deviceType 直接匹配，
  /// 这里只找真正的单镜头设备。
  private static func physicalDevice(for lens: String) -> AVCaptureDevice? {
    let type: AVCaptureDevice.DeviceType
    switch lens {
    case "ultraWide": type = .builtInUltraWideCamera
    case "wide": type = .builtInWideAngleCamera
    case "telephoto": type = .builtInTelephotoCamera
    default: return nil
    }
    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: [type], mediaType: .video, position: .back
    )
    return discovery.devices.first
  }

  /// 换掉当前的相机输入。失败时保持原状，不影响正在进行的预览。
  private func switchToDevice(_ device: AVCaptureDevice) -> Bool {
    guard let oldInput = session.inputs
      .compactMap({ $0 as? AVCaptureDeviceInput }).first else { return false }
    // 已经是这个设备就不用换。
    // 必须比 uniqueID，不能比 deviceType：前后摄像头都是 .builtInWideAngleCamera，
    // 按类型比较会判定"已经是同一台"，直接 return true，翻转按钮因此毫无反应。
    if oldInput.device.uniqueID == device.uniqueID { return true }

    guard let newInput = try? AVCaptureDeviceInput(device: device) else {
      NSLog("switchToDevice: cannot create input for \(device.deviceType.rawValue)")
      return false
    }
    session.beginConfiguration()
    session.removeInput(oldInput)
    guard session.canAddInput(newInput) else {
      // 换不进去就把原来的装回去，别把预览弄黑。
      session.addInput(oldInput)
      session.commitConfiguration()
      NSLog("switchToDevice: canAddInput failed, rolled back")
      return false
    }
    session.addInput(newInput)
    session.commitConfiguration()
    configureFocus(device)
    // 换设备后连接是新建的，旋转要重新设一次。
    updateVideoRotation()
    return true
  }

  /// 前后摄像头翻转。返回切换后是否为前置。
  ///
  /// 前置镜头没有超广角/长焦，切过去后焦段会退回广角；切回后置时回到广角，
  /// 用户想再换焦段可以自己点。翻转会重建连接，所以旋转要重新设一次
  /// （switchToDevice 里已经处理）。
  private func flipCamera() -> Bool {
    guard let current = videoDevice else { return false }
    let toFront = (current.position != .front)
    let position: AVCaptureDevice.Position = toFront ? .front : .back
    guard let device = AVCaptureDevice.default(
      .builtInWideAngleCamera, for: .video, position: position
    ) else {
      NSLog("flipCamera: no device for position \(position.rawValue)")
      return false
    }
    guard switchToDevice(device) else { return false }
    manualZoom = 1.0
    applyZoom(device, to: 1.0)
    NSLog("flipCamera -> \(toFront ? "front" : "back")")
    return toFront
  }

  // MARK: - Recording
  /// 只登记“要开始录制”，真正的 writer 在第一帧到达时才创建。
  /// 旋转生效后帧是竖屏的（720×1280），创建前不知道尺寸，
  /// 提前按横屏写死会把画面压扁，所以必须等首帧。
  private func startRecording(
    trackingNo: String,
    lines: [String],
    quality: String,
    result: @escaping FlutterResult
  ) {
    guard !isRecording else {
      result(FlutterError(code: "state", message: "already recording", details: nil))
      return
    }
    // 落盘分辨率跟随设置页。720P 省空间，1080P 更清晰。
    // 注意这**只影响录制文件**，采集和分析始终是 4K——
    // 远处条码能不能解出来，靠的是采集端的像素，跟落盘尺寸无关。
    recordLongEdge = (quality == "p720") ? 1280 : 1920
    let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("recordings", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let safe = trackingNo.replacingOccurrences(
      of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression
    )
    let url = dir.appendingPathComponent("\(safe)_\(Int(Date().timeIntervalSince1970)).mp4")

    outputURL = url
    updateWatermarkLines(lines)
    recordingStartTime = nil
    assetWriter = nil
    videoInput = nil
    pixelBufferAdaptor = nil
    isRecording = true
    result(nil)
    eventSink?(["type": "state", "status": "recording"])
  }

  /// 首帧到达时按它的真实尺寸建 writer。尺寸一路到底保持不变。
  ///
  /// 注意：AVAssetWriter 一旦尝试写入就会在目标路径生成文件，失败后不能用同一路径重试
  /// （文件已存在会直接抛错）。所以这里只有一次机会，失败就标记 writerError，
  /// 由 stopRecording 报错——否则会留下一个打不开的空 mp4。
  private func makeWriter(for pixelBuffer: CVPixelBuffer) -> Bool {
    guard let url = outputURL else { return false }
    try? FileManager.default.removeItem(at: url)
    // 采集是 4K，但落盘是 1080p（见 overlay），这里必须用**落盘**尺寸，
    // 否则适配器创建的缓冲区尺寸和实际 append 的帧对不上，编码会失败。
    let srcWidth = CVPixelBufferGetWidth(pixelBuffer)
    let srcHeight = CVPixelBufferGetHeight(pixelBuffer)
    let scale = min(1, recordLongEdge / Double(max(srcWidth, srcHeight)))
    // 编码器要求宽高是偶数。
    func even(_ v: Double) -> Int { max(2, Int(v.rounded(.down)) / 2 * 2) }
    let width = even(Double(srcWidth) * scale)
    let height = even(Double(srcHeight) * scale)

    let writer: AVAssetWriter
    do {
      writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    } catch {
      writerError = error
      NSLog("makeWriter failed: \(error)")
      return false
    }
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
    ])
    input.expectsMediaDataInRealTime = true
    guard writer.canAdd(input) else {
      writerError = NSError(
        domain: "recorder", code: -1,
        userInfo: [NSLocalizedDescriptionKey: "writer cannot add video input"]
      )
      return false
    }
    writer.add(input)
    pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ]
    )
    guard writer.startWriting() else {
      writerError = writer.error
      NSLog("startWriting failed: \(String(describing: writer.error))")
      return false
    }
    assetWriter = writer
    videoInput = input
    firstFrameSize = CGSize(width: width, height: height)
    return true
  }

  private func stopRecording(result: @escaping FlutterResult) {
    guard isRecording else {
      result(FlutterError(code: "state", message: "not recording", details: nil))
      return
    }
    isRecording = false
    updateWatermarkLines([])

    // writer 没建起来（相机没出画面、或建 writer 失败）：
    // 此时没有任何有效数据，删掉残留文件并报错，不要交出一个打不开的空 mp4。
    guard let writer = assetWriter, let url = outputURL, recordingStartTime != nil else {
      let reason = writerError?.localizedDescription ?? "no frames captured"
      let leftover = outputURL
      cleanupWriter()
      if let leftover { try? FileManager.default.removeItem(at: leftover) }
      DispatchQueue.main.async {
        result(FlutterError(code: "empty", message: reason, details: nil))
        self.eventSink?(["type": "state", "status": "previewing"])
      }
      return
    }

    videoInput?.markAsFinished()

    writer.finishWriting { [weak self] in
      guard let self else { return }
      let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
      let hash = (try? Data(contentsOf: url)).map { SHA256.hash($0) } ?? ""
      let failed = writer.status == .failed
      let saveError = writer.error
      self.cleanupWriter()
      DispatchQueue.main.async {
        if failed || size == 0 {
          try? FileManager.default.removeItem(at: url)
          result(FlutterError(
            code: "io",
            message: saveError?.localizedDescription ?? "writer finished without data",
            details: nil
          ))
        } else {
          result([
            "segmentPaths": [url.path],
            "segmentHashes": [hash],
            "sizeBytes": size,
          ])
        }
        self.eventSink?(["type": "state", "status": "previewing"])
      }
    }
  }

  private func cleanupWriter() {
    assetWriter = nil
    videoInput = nil
    pixelBufferAdaptor = nil
    outputURL = nil
    recordingStartTime = nil
    firstFrameSize = nil
    writerError = nil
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

  /// 识别条码。
  ///
  /// 只用一个固定方向（.up）。之前"两个方向都试、哪个出结果用哪个"的做法
  /// 会在碰巧识别成功时把方向钉死到错的那一个，之后每一帧都在错误的坐标系里
  /// 检测，表现为：条码肉眼清晰可读却一直"未解码"，且橙框画在完全无关的位置。
  /// 从真机截图确认：水印文字是正的，说明缓冲区本来就是竖屏正向，.up 才对。
  private func detectBarcode(in pixelBuffer: CVPixelBuffer) {
    // 第一轮：整幅画面。绝大多数情况在这一步就出结果。
    if let r = runBarcodeDetection(pixelBuffer, orientation: .up),
       let obs = r.observation {
      handle(result: obs)
      return
    }

    // 整幅画面没读出内容，但可能已经检测到框了——位置仍然有用，先记下来。
    if let r = runBarcodeDetection(pixelBuffer, orientation: .up),
       let box = r.box {
      trackBarcodeBox(box)
      // 框存在但读不出内容：围绕这个框裁一块放大再试一次。
      // 面单在画面哪个位置都能跟过去，不用把手机贴上去。
      if let s = tryCropAround(pixelBuffer, box: box) {
        handle(result: s.observation)
        return
      }
    }

    // 连框都没有：面单可能在任何位置、也可能太小，按分块逐块放大扫。
    framesWithoutBarcode += 1
    if framesWithoutBarcode % 2 == 0 {
      if let hit = scanTiles(pixelBuffer) {
        handle(result: hit)
        return
      }
    }
    // 超过约 1 秒都没检测到任何框，就把旧框清掉。
    // 之前这里一直传 lastBarcodeBox，屏幕上会继续画着上一次的位置——
    // 真机截图里能看到两帧画面完全不同、橙框却分毫不差地停在同一个地方。
    if framesWithoutBarcode > 6 {
      lastBarcodeBox = nil
    }
    emitDiagnostics(box: lastBarcodeBox, decoded: false)
  }

  /// 在已知条码框周围裁一块放大再识别。
  /// 只要 Vision 能给出框，哪怕解不出内容，就说明位置对了，值得再放大一次。
  private func tryCropAround(
    _ pixelBuffer: CVPixelBuffer,
    box: CGRect
  ) -> (observation: VNBarcodeObservation, box: CGRect)? {
    let crop = cropAround(box)
    lastSoftwareZoom = 1 / max(crop.width, 0.01)
    guard let r = runBarcodeDetection(
      pixelBuffer, orientation: .up, crop: crop
    ), let obs = r.observation else { return nil }
    return (obs, r.box ?? box)
  }

  /// 分块扫描：把画面切成 3x3，每块单独放大后识别。
  ///
  /// 之前只在画面中心裁一块。如果面单不在正中（很常见——手持时往往偏下），
  /// 再怎么放大也扫不到。分块能覆盖整个画面，代价是没识别到时多跑几次 Vision。
  /// 只作用在识别图上，录制画面一点不受影响。
  ///
  /// 坐标说明：3 列起点 0 / 0.3 / 0.6，每块宽 0.4 —— 相邻块重叠 0.1，
  /// 最后一列 0.6+0.4=1.0 正好贴到右边缘。纵向同理。
  /// 这样九块完整铺满画面，条码不会落在任何缝隙里。
  private func scanTiles(_ pixelBuffer: CVPixelBuffer) -> VNBarcodeObservation? {
    // 每轮从不同块开始，避免总在同一块上排队，几轮内能覆盖全部九个位置。
    let tileStart = framesWithoutBarcode / 2 % 9
    for offset in 0..<9 {
      let index = (tileStart + offset) % 9
      let col = CGFloat(index % 3)
      let row = CGFloat(index / 3)
      let w: CGFloat = 0.4
      let h: CGFloat = 0.4
      // 0.3 是块间距，0.4 是块宽：起点 0/0.3/0.6，覆盖到 1.0。
      let x = min(col * 0.3, 1 - w)
      let y = min(row * 0.3, 1 - h)
      let crop = CGRect(x: x, y: y, width: w, height: h)
      lastSoftwareZoom = 1 / w
      if let r = runBarcodeDetection(
        pixelBuffer, orientation: analysisOrientation, crop: crop
      ), let box = r.box {
        trackBarcodeBox(box)
        if let obs = r.observation { return obs }
      }
    }
    return nil
  }

  /// 跑一次检测，可选先按归一化区域裁切。
  ///
  /// 裁切只作用于送给 Vision 的这一份图，**录制帧完全不受影响**。
  /// 这是「不用把手机贴到面单上」的关键：识别可以放大，录制画面保持原样。
  ///
  /// 关于 4K：不裁切时先把整帧降到 1080p 再交给 Vision。原因是 Vision 内部本来
  /// 就会把大图降采样，直接喂 4K 只是白白多搬一份 8MP 数据，每秒十几次会明显掉帧。
  /// 真正的收益在**裁切**这条路径上：从 4K 原图裁一小块，比从 1080p 裁同等比例
  /// 的小块多出 4 倍像素，这才是我要的。
  private func runBarcodeDetection(
    _ pixelBuffer: CVPixelBuffer,
    orientation: CGImagePropertyOrientation,
    crop: CGRect? = nil
  ) -> (observation: VNBarcodeObservation?, box: CGRect?)? {
    let request = makeBarcodeRequest()

    let handler: VNImageRequestHandler
    if let crop {
      var image = CIImage(cvPixelBuffer: pixelBuffer)
      let extent = image.extent
      let rect = CGRect(
        x: extent.minX + crop.minX * extent.width,
        y: extent.minY + crop.minY * extent.height,
        width: crop.width * extent.width,
        height: crop.height * extent.height
      ).integral
      image = image.cropped(to: rect)
      image = image.transformed(
        by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY)
      )
      // 裁出来的区域交给 Vision 前先放大到足够大。放大倍数按裁切区的实际
      // 像素数决定，而不是写死 3 倍：采集是 4K 时，一块 0.4×0.4 的区域本来
      // 就有 1536×864，再放大 3 倍会变成 4608×2592 的 12MP 图，Vision 处理
      // 这种尺寸会明显卡顿，而识别率并不会更高。
      // 目标是让长边落在 1600 左右——Vision 在这个尺度上识别率最好，也最省时。
      let croppedWidth = rect.width
      let upscale = max(1, min(3, 1600 / max(croppedWidth, 1)))
      if upscale > 1 {
        image = image.transformed(by: CGAffineTransform(scaleX: upscale, y: upscale))
      }
      guard let cg = Self.ciContext.createCGImage(image, from: image.extent) else {
        return nil
      }
      handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
    } else {
      // 不裁切时先降到 1080p：Vision 内部本来就会降采样大图，
      // 直接喂 4K 只是多搬一份 8MP 数据，每秒十几次会明显掉帧。
      if let scaled = downscaledForPreview(pixelBuffer) {
        handler = VNImageRequestHandler(
          cvPixelBuffer: scaled, orientation: orientation, options: [:]
        )
      } else {
        handler = VNImageRequestHandler(
          cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:]
        )
      }
    }

    guard (try? handler.perform([request])) != nil else { return nil }
    let results = request.results ?? []
    func mapBack(_ box: CGRect) -> CGRect {
      guard let crop else { return box }
      return CGRect(
        x: crop.minX + box.minX * crop.width,
        y: crop.minY + box.minY * crop.height,
        width: box.width * crop.width,
        height: box.height * crop.height
      )
    }
    // 优先挑读得出内容的那一个。
    if let withPayload = results.first(where: {
      $0.payloadStringValue?.isEmpty == false
    }) {
      return (withPayload, mapBack(withPayload.boundingBox))
    }
    // 读不出内容也没关系，位置仍然有用——用它去裁切放大。
    if let any = results.first {
      return (nil, mapBack(any.boundingBox))
    }
    return (nil, nil)
  }

  /// 软件放大档位轮换。只作用于识别用的裁切图，不影响录制画面。
  ///
  /// 档位开到 5 倍是有意的：摄像头离面单较远时，条码在 1280x720 的画面里可能
  /// 只有几十个像素宽，Vision 连框都检测不出来。裁切 1/5 区域再放大后，
  /// 条码的有效像素数提升 25 倍，才够解码。
  /// 代价是裁切图分辨率低，所以档位要轮换着试——总有一档刚好。
  private func nextSoftwareZoom() -> CGFloat {
    if lastSoftwareZoom < 1.4 { return 2.0 }
    if lastSoftwareZoom < 2.4 { return 3.5 }
    if lastSoftwareZoom < 4.0 { return 5.0 }
    return 1
  }

  /// 以画面中心为锚点裁一块，等价于对识别图做软件变焦。
  private func centerCrop(softwareZoom: CGFloat) -> CGRect {
    let s = max(softwareZoom, 1)
    let w = 1 / s
    return CGRect(x: (1 - w) / 2, y: (1 - w) / 2, width: w, height: w)
  }

  /// 在条码框周围裁一块（比框大几倍，留出余量）。
  private func cropAround(_ box: CGRect) -> CGRect {
    let w = min(max(box.width * 3, 0.25), 1)
    let h = min(max(box.height * 4, 0.15), 1)
    let x = min(max(box.midX - w / 2, 0), 1 - w)
    let y = min(max(box.midY - h / 2, 0), 1 - h)
    return CGRect(x: x, y: y, width: w, height: h)
  }

  private func detectBarcode(in cgImage: CGImage) {
    let request = makeBarcodeRequest()
    let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
    try? handler.perform([request])
    handle(result: request.results?.first)
  }

  /// 条码识别请求。
  ///
  /// 只用 SDK 里确实存在的两个设置：
  /// - symbologies：只保留快递面单会用的，减少误判和计算量。
  /// - revision：用最新算法版本，对远景、倾斜、低对比度条码检测率更高。
  ///
  /// 注意：VNDetectBarcodesRequest 没有「开关解码」这类属性（查过 iOS 16.2
  /// SDK 头文件确认）。它默认就会解码，读不出内容单纯是图像里条码太小或太糊，
  /// 只能靠提高分辨率和分块放大解决。
  private func makeBarcodeRequest() -> VNDetectBarcodesRequest {
    let request = VNDetectBarcodesRequest()
    request.symbologies = [
      .code128,   // 快递面单最常用
      .code39,
      .code93,
      .ean13,
      .ean8,
      .itf14,
      .qr,
      .dataMatrix,
    ]
    if let latest = VNDetectBarcodesRequest.supportedRevisions.last {
      request.revision = latest
    }
    return request
  }

  private func handle(result observation: VNBarcodeObservation?) {
    guard let observation else {
      // 这一帧没检测到条码：交给空闲回落逻辑决定要不要缩回广角。
      return
    }

    // Vision 可能“看到了条码但读不出内容”（条码太小、模糊）。
    // 这种情况 payload 为空，但 boundingBox 仍然有效。
    // 放大这一步已经在 detectBarcode 里用裁切做完了——那里只动识别图，不动录制画面。
    // 这里只把对焦点移过去，**绝不改相机焦段**：用户要的是完整记录打包过程，
    // 画面突然拉到 3 倍只剩一张面单，证据就没用了。
    let hasPayload = (observation.payloadStringValue?.isEmpty == false)
    trackBarcodeBox(observation.boundingBox)

    guard hasPayload else {
      focusOnly(at: observation.boundingBox)
      emitDiagnostics(box: observation.boundingBox, decoded: false)
      return
    }

    let code = observation.payloadStringValue!.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !code.isEmpty else { return }
    let now = Date()
    lastBarcodeAt = now
    if code == lastCode, now.timeIntervalSince(lastCodeAt) < sameCodeCooldown { return }
    lastCode = code
    lastCodeAt = now
    // 这一单已经读出来了，软件放大回到 1x 待命。
    lastSoftwareZoom = 1
    framesWithoutBarcode = 0

    focusOnly(at: observation.boundingBox)
    emitDiagnostics(box: observation.boundingBox, decoded: true)
    DispatchQueue.main.async {
      self.eventSink?(["type": "scan", "raw": code, "source": "camera"])
    }
  }

  /// 只把对焦点和测光点移到指定位置。
  /// 不改焦段——那是用户用镜头预设按钮控制的事。
  private func focusOnly(at boundingBox: CGRect) {
    sessionQueue.async { [weak self] in
      guard let self, let device = self.videoDevice else { return }
      let cx = boundingBox.midX
      let cy = 1 - boundingBox.midY
      do {
        try device.lockForConfiguration()
        if device.isFocusPointOfInterestSupported {
          device.focusPointOfInterest = CGPoint(x: cx, y: cy)
          if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
          }
        }
        if device.isExposurePointOfInterestSupported {
          device.exposurePointOfInterest = CGPoint(x: cx, y: cy)
          // 开灯时光线突变，用连续曝光让画面自己跟上。
          if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
          }
        }
        device.unlockForConfiguration()
      } catch {
        NSLog("focusOnly failed: \(error)")
      }
    }
  }

  /// 把识别过程的中间状态发给 Dart 侧，录制页会画在屏幕角落。
  ///
  /// 为什么要发：模拟器没有摄像头，识别/对焦/变焦这些在本机一行都跑不到，
  /// 只能靠真机截图定位问题。把这些数字显示出来，一眼就能看出是
  /// “没检测到框”“检测到了没放大”还是“放大了读不出”。
  private func emitDiagnostics(box: CGRect?, decoded: Bool) {
    // 每一项都先落成显式类型，再组字典。
    // 直接在字典字面量里混写 Optional 解包和三目表达式，
    // Swift 的类型推断会退化到编译超时（实测会报 type-check 超时）。
    let left: Double = box.map { RecordingMath.flipVertically($0).left } ?? 0
    let top: Double = box.map { RecordingMath.flipVertically($0).top } ?? 0
    let right: Double = box.map { RecordingMath.flipVertically($0).right } ?? 0
    let bottom: Double = box.map { RecordingMath.flipVertically($0).bottom } ?? 0
    let zoom: Double = Double(currentZoom())
    let boxWidth: Double = Double(box?.width ?? 0)
    let orientation: String = "up"
    let framesWithout: Int = framesWithoutBarcode

    let payload: [String: Any] = [
      "type": "barcodeBox",
      "left": left,
      "top": top,
      "right": right,
      "bottom": bottom,
      "zoom": zoom,
      "boxWidth": boxWidth,
      "decoded": decoded,
      "orientation": orientation,
      "framesWithout": framesWithout,
    ]
    DispatchQueue.main.async {
      self.eventSink?(payload)
    }
  }

  /// 记录这一帧检测到的条码位置。用于空闲回落判断“画面里还有没有面单”，
  /// 与是否读得出内容无关。
  private func trackBarcodeBox(_ box: CGRect) {
    lastBarcodeAt = Date()
    lastBarcodeBox = box
    framesWithoutBarcode = 0
  }

  /// 真正把变焦倍数下发到设备。
  ///
  /// 两种情况区别对待：
  /// - 用户手动选焦段（manualZoom 非空）：直赋值，立即生效。
  ///   跨镜头切换（1x → 0.5x 超广角）时 ramp 会被系统按自己的节奏推迟，
  ///   表现就是“点了没反应”。
  /// - 让位给识别（manualZoom 为空）：ramp 平滑过渡，画面不跳。
  private func applyZoom(_ device: AVCaptureDevice, to factor: CGFloat) {
    let clamped = max(
      device.minAvailableVideoZoomFactor,
      min(factor, device.maxAvailableVideoZoomFactor)
    )
    let isManual = manualZoom != nil
    do {
      try device.lockForConfiguration()
      if isManual {
        device.videoZoomFactor = clamped
      } else {
        device.ramp(toVideoZoomFactor: clamped, withRate: 8)
      }
      device.unlockForConfiguration()
      NSLog(
        "zoom \(isManual ? "manual" : "auto") -> \(String(format: "%.2f", clamped))"
          + " (\(String(format: "%.2f", device.minAvailableVideoZoomFactor))"
          + "..\(String(format: "%.2f", device.maxAvailableVideoZoomFactor)))"
      )
    } catch {
      NSLog("applyZoom failed: \(error)")
    }
  }


  /// 识别不再改相机焦段，这里的自动缩回也就没有意义了。
  /// 保留一个空实现会让人以为它还在起作用，直接删掉更清楚。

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
    guard let rawBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

    // 旋转在这里一次性做完，之后预览、录制、识别全都用转正后的这一份。
    //
    // 为什么不用 connection.videoRotationAngle：它在前后摄像头上的行为不稳定，
    // 换了 input 之后可能不生效、也可能只对某一路输出生效，表现就是"翻转后
    // 画面还是歪的"，而且没有任何报错。改成自己转像素，结果是确定的。
    let pixelBuffer = rotatedToPortrait(rawBuffer)

    // 预览纹理必须每帧都刷新，否则 Flutter 纹理永远是空的，预览区只是一块黑底。
    // 录制中送带水印的那一帧，让屏幕和录下来的画面完全一致。
    var frameForPreview = pixelBuffer
    var previewNeedsScale = true

    if isRecording {
      // 第一帧到了才知道画面实际尺寸，这时才建 writer。
      if assetWriter == nil {
        _ = makeWriter(for: pixelBuffer)
      }
      if let adaptor = pixelBufferAdaptor, let writer = assetWriter,
         let input = videoInput, writer.status == .writing {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if recordingStartTime == nil {
          recordingStartTime = time
          writer.startSession(atSourceTime: time)
        }
        if input.isReadyForMoreMediaData, let overlaid = overlay(pixelBuffer: pixelBuffer) {
          adaptor.append(overlaid, withPresentationTime: time)
          // 带水印的那一帧已经是 1080p 了，预览直接用它，不需要再缩。
          frameForPreview = overlaid
          previewNeedsScale = false
        }
      }
    }

    // 采集是 4K（33MB/帧），原样丢给 Flutter 纹理会明显卡顿。
    // 预览缩到 1080p 再送，屏幕上根本看不出区别。
    if previewNeedsScale,
       let scaled = downscaledForPreview(frameForPreview) {
      frameForPreview = scaled
    }

    texture?.update(frameForPreview)
    textureRegistry?.textureFrameAvailable(previewTextureId ?? -1)

    // 识别在录制中也要继续跑：切单靠的就是录制中持续读到下一张面单。
    // 用跳帧的方式降低开销，编码仍然逐帧进行。
    frameTick += 1
    if frameTick % analyzeEveryFrames == 0 {
      detectBarcode(in: pixelBuffer)
    }

    // 先对上焦，条码才识别得出来。这里不等识别结果，定期主动对一次画面中心；
    // 否则对不上焦就识别不到、识别不到就不对焦，面单永远拍不清。
    framesSinceFocus += 1
    if framesSinceFocus >= analyzeEveryFrames * 3 {
      framesSinceFocus = 0
      focusCenter()
    }
  }

  /// 改水印文字时同时清缓存，否则单号换了画面还是上一单的字。
  /// 把水印文字画成一张全屏透明图，方向由 UIKit 保证是正的。
  ///
  /// 之前是直接在像素缓冲区上用 CGContext 画字，结果字是反的：
  /// CGContext 的原点在左下，而 CVPixelBuffer 的内存是自上而下的，
  /// 两套坐标系叠在一起，字就被上下翻过来了。改成先画成 UIImage 再交给
  /// Core Image 合成，两边走同一套渲染路径，方向一定一致。
  private func watermarkImage(width: Int, height: Int, now: Date) -> CIImage? {
    let second = Int(now.timeIntervalSince1970)
    if let cached = watermarkCache, cached.second == second { return cached.image }

    let size = CGSize(width: CGFloat(width), height: CGFloat(height))
    let lines = RecordingMath.watermarkLines(
      now: now, businessLines: watermarkLines, formatter: timeFormatter
    )
    // 字号按「和预览里那一层看起来一样大」换算。
    // 预览层用的是 AppTextStyles.caption 的 12pt，铺在 390pt 宽的屏幕上，
    // 而这一帧是 1080x1920——12 / 390 * 1920 ≈ 59 分之一，取 0.0172。
    // 之前写 0.024，成片里的字比屏幕上看到的大了一圈，两条对照着看很割裂。
    let fontSize = size.height * 0.0172
    // 字体也要和预览层一致：AppTextStyles.mono 是系统字体 + 等宽数字
    // （fontFeatures: tabularFigures）。对应到 UIKit 就是给系统字体打开
    // 等宽数字特性——数字每秒跳动时不会左右抖，汉字又保持正常字形。
    let base = UIFont.systemFont(ofSize: fontSize, weight: .medium)
    let font: UIFont
    if let descriptor = base.fontDescriptor.withDesign(.default) {
      font = UIFont(
        descriptor: descriptor.addingAttributes([
          .featureSettings: [
            [
              UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
              UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector,
            ],
          ],
        ]),
        size: fontSize
      )
    } else {
      font = base
    }
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: UIColor.white,
      .kern: fontSize * 0.02,
    ]
    // 加一圈描边，浅色面单上白字才不会糊成一片。
    let shadow = NSShadow()
    shadow.shadowColor = UIColor.black.withAlphaComponent(0.9)
    shadow.shadowBlurRadius = fontSize * 0.45
    shadow.shadowOffset = .zero

    // 必须显式把 scale 固定成 1：UIGraphicsImageRenderer 默认按屏幕 scale
    // （iPhone 上是 3x）生成位图，于是 1080x1920 的帧会得到一张 3240x5760 的
    // 水印图。它和帧合成后整体范围被撑成 3240x5760，而最后 render 的 bounds
    // 只有 1080x1920，取的是**左下角**那一块——时间戳画在图的顶部，正好在
    // 取景范围之外，成片里就看不到时间了。预览里也会看到水印位置偏到左下。
    // scale 固定 1 后，水印图尺寸和帧像素严格一致，位置和范围都能对上。
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)

    // 画在左下角：和预览里给用户看的那份位置一致，成片和屏幕所见相同。
    // 录制页本身就在这块画面的上方压了状态角标，水印放下面不会撞在一起。
    //
    // 边距也按预览层的比例来：预览层时间戳左边距是 AppSpacing.lg = 16pt，
    // 铺在 375pt 宽的屏幕上，折到 1080 宽就是 4.27% ≈ 46px。而这里
    // fontSize ≈ 33px，所以取 1.4 个 fontSize 才和屏幕上对齐。
    var lineAttrs = attrs
    lineAttrs[.shadow] = shadow
    let rendered = lines.map { NSAttributedString(string: $0, attributes: lineAttrs) }
    let lineGap = fontSize * 0.4
    let blockHeight = rendered.reduce(0.0) { $0 + $1.size().height + lineGap } - lineGap
    let marginX = fontSize * 1.4
    let marginY = fontSize

    let image = renderer.image { _ in
      var y = size.height - marginY - blockHeight
      for str in rendered {
        str.draw(at: CGPoint(x: marginX, y: y))
        y += str.size().height + lineGap
      }
    }
    guard let cg = image.cgImage else { return nil }
    let ci = CIImage(cgImage: cg)
    watermarkCache = (second, ci)
    return ci
  }

  /// 预览用的降采样。4K 帧直接交给 Flutter 会明显掉帧，缩到 1080p 后
  /// 屏上效果几乎看不出差别，但传递和渲染的开销降到 1/4。
  ///
  /// 只在**不录制**时用到（录制中已经有 overlay 生成的 1080p 帧了）。
  private func downscaledForPreview(_ pixelBuffer: CVPixelBuffer) -> CVPixelBuffer? {
    let srcWidth = CVPixelBufferGetWidth(pixelBuffer)
    let srcHeight = CVPixelBufferGetHeight(pixelBuffer)
    guard max(srcWidth, srcHeight) > Int(recordLongEdge) else { return nil }
    let scale = recordLongEdge / Double(max(srcWidth, srcHeight))
    func even(_ v: Double) -> Int { max(2, Int(v.rounded(.down)) / 2 * 2) }
    let width = even(Double(srcWidth) * scale)
    let height = even(Double(srcHeight) * scale)
    var output: CVPixelBuffer?
    let attrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
      kCVPixelBufferIOSurfacePropertiesKey as String: [:] as CFDictionary,
    ]
    guard CVPixelBufferCreate(
      kCFAllocatorDefault, width, height,
      kCVPixelFormatType_32BGRA, attrs as CFDictionary, &output
    ) == kCVReturnSuccess, let out = output else { return nil }
    let frame = CIImage(cvPixelBuffer: pixelBuffer)
      .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    Self.ciContext.render(
      frame, to: out,
      bounds: CGRect(x: 0, y: 0, width: width, height: height),
      colorSpace: CGColorSpaceCreateDeviceRGB()
    )
    return out
  }

  /// 把水印烧进画面：时间、模式+单号、打包员。整个合成走 Core Image。
  ///
  /// 采集是 4K，但写进视频的固定是 1080p。原因：
  /// - 4K 一分钟约 350MB，仓库一天录下来根本存不下，也没必要，
  ///   证据视频看的是打包过程，1080p 完全够。
  /// - 缩放由 Core Image 在 GPU 上顺手做完（同一趟渲染，几乎不额外花时间），
  ///   不需要单独再跑一遍。
  private func overlay(pixelBuffer: CVPixelBuffer) -> CVPixelBuffer? {
    let srcWidth = CVPixelBufferGetWidth(pixelBuffer)
    let srcHeight = CVPixelBufferGetHeight(pixelBuffer)
    let scale = min(1, recordLongEdge / Double(max(srcWidth, srcHeight)))
    // 必须和 makeWriter 算出完全一致的尺寸：适配器缓冲区是按 writer 建的，
    // 少一个像素就对不上，append 会整帧失败。
    func even(_ v: Double) -> Int { max(2, Int(v.rounded(.down)) / 2 * 2) }
    let width = even(Double(srcWidth) * scale)
    let height = even(Double(srcHeight) * scale)
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    var output: CVPixelBuffer?
    let attrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
      // 编码器直接把这块内存上传给 GPU，必须是 IOSurface 支撑的，否则 append 会失败。
      kCVPixelBufferIOSurfacePropertiesKey as String: [:] as CFDictionary,
    ]
    guard CVPixelBufferCreate(
      kCFAllocatorDefault, width, height,
      kCVPixelFormatType_32BGRA, attrs as CFDictionary, &output
    ) == kCVReturnSuccess, let out = output else { return nil }

    var frame = CIImage(cvPixelBuffer: pixelBuffer)
    if scale < 1 {
      // 4K → 1080p。rotate 不用管，方向已经在连接层处理过了。
      frame = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }
    if let wm = watermarkImage(width: width, height: height, now: Date()) {
      frame = wm.composited(over: frame)
    }
    Self.ciContext.render(
      frame, to: out, bounds: bounds, colorSpace: CGColorSpaceCreateDeviceRGB()
    )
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
