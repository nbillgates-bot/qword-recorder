import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var recorder: RecorderController?
  private var storeKit: StoreKitBridge?
  private var photoSaver: PhotoSaverBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let registry = controller.registrar(forPlugin: "RecorderPreview")!.textures()
      let instance = RecorderController(
        messenger: controller.binaryMessenger,
        viewController: controller,
        registry: registry
      )
      instance.attach()
      recorder = instance

      // 与 Android 对齐：业务层通过这个通道取纹理 ID、申请权限。
      let previewChannel = FlutterMethodChannel(
        name: "recorder/preview",
        binaryMessenger: controller.binaryMessenger
      )
      let deepLinkChannel = FlutterMethodChannel(
        name: "recorder/deeplink",
        binaryMessenger: controller.binaryMessenger
      )
      NotificationCenter.default.addObserver(
        forName: Notification.Name("qwordrec.deepLink"),
        object: nil,
        queue: .main
      ) { note in
        let cmd = (note.userInfo?["command"] as? String) ?? ""
        deepLinkChannel.invokeMethod("open", arguments: "qwordrec://\(cmd)")
      }

      // 内购：自己写的 StoreKit 桥接。见 StoreKitBridge.swift 顶部说明。
      let iap = StoreKitBridge(messenger: controller.binaryMessenger)
      iap.attach()
      iap.attachEvents(
        FlutterEventChannel(
          name: "recorder/iap/events",
          binaryMessenger: controller.binaryMessenger
        )
      )
      storeKit = iap

      // 保存到相册：自己走 PhotoKit，能如实回报「权限不足 / 只选了部分照片」。
      let photos = PhotoSaverBridge(messenger: controller.binaryMessenger)
      photos.attach()
      photoSaver = photos

      previewChannel.setMethodCallHandler { [weak instance] call, result in
        switch call.method {
        case "getTextureId":
          result(instance?.previewTextureId ?? -1)
        case "getDocumentsPath":
          result(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path)
        case "requestCameraPermission":
          AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async { result(granted) }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// 调试入口：qwordrec://inject?trackingNo=xxx 触发一次测试面单注入，
  /// 用于在没有真机相机时自动化验证“识别 → 开录 → 切单”。
  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.scheme == "qwordrec" {
      let cmd = url.host ?? url.path.replacingOccurrences(of: "/", with: "")
      let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?.reduce(into: [String: String]()) { $0[$1.name] = $1.value } ?? [:]
      NotificationCenter.default.post(
        name: Notification.Name("qwordrec.deepLink"),
        object: nil,
        userInfo: ["command": cmd, "params": params]
      )
      return true
    }
    return super.application(app, open: url, options: options)
  }
}
