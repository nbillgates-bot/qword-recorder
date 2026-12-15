import Flutter
import Photos

/// 把视频存进系统相册（iOS）。
///
/// 为什么不用 gal：它把「建相册 + 加入相册」和「创建 asset」揉在一次
/// performChanges 里，回调只反映相册那一步的错误，asset 其实没落地也可能
/// 报成功。用户看到「已保存到相册」却在相册里找不到，走的就是这条路。
///
/// 这里自己做，并且做了三件 gal 没做的事：
///   1. 把授权状态分清楚：`authorized` 是真能建相册，`limited`（只勾了部分
///      照片）建相册会失败，必须如实回报，不能冒充成功；
///   2. 保存后按 localIdentifier 回查一次，确认 asset 真的存在；
///   3. 显式设置 creationDate，保证新视频排在「最近项目」最前面，
///      而不是按文件里的时间戳乱序。
///
/// 返回给 Dart 的 status：
///   `saved`   存好了（相册也加进去了）
///   `limited` 视频存进去了，但相册没建成 —— 系统只允许访问部分照片
///   `denied`  没有相册权限
///   `missing` 源文件不存在
///   `noSpace` 手机空间不够
///   `failed`  存失败，message 里带系统错误原文
final class PhotoSaverBridge: NSObject {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "recorder/photos", binaryMessenger: messenger)
    super.init()
  }

  func attach() {
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "saveVideo" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.saveVideo(call, result: result)
    }
  }

  private func saveVideo(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String,
          !path.isEmpty
    else {
      result(FlutterError(code: "BAD_ARGS", message: "缺少视频路径", details: nil))
      return
    }
    let url = URL(fileURLWithPath: path)
    guard FileManager.default.fileExists(atPath: url.path) else {
      result(["status": "missing"])
      return
    }
    let album = (args["album"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

    ensureAccess { [weak self] status in
      switch status {
      case .authorized, .limited:
        self?.write(url: url, album: album, authorization: status, result: result)
      case .denied, .restricted:
        result(["status": "denied"])
      case .notDetermined:
        // 用户在弹窗里点了取消（没做选择），等同于没给权限。
        result(["status": "denied"])
      @unknown default:
        result(["status": "denied"])
      }
    }
  }

  /// 只在「还没问过」时弹系统授权框；已经表过态的绝不再弹，否则会打扰用户。
  private func ensureAccess(_ completion: @escaping (PHAuthorizationStatus) -> Void) {
    let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    guard current == .notDetermined else {
      DispatchQueue.main.async { completion(current) }
      return
    }
    PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
      DispatchQueue.main.async { completion(status) }
    }
  }

  private func write(
    url: URL,
    album: String?,
    authorization: PHAuthorizationStatus,
    result: @escaping FlutterResult
  ) {
    // 相册必须在 change block 外面先查好：block 里只能做变更，不能 fetch。
    let existingAlbum = album.flatMap { findAlbum(title: $0) }
    var assetIdentifier = ""
    var albumAdded = false

    PHPhotoLibrary.shared().performChanges({
      let request = PHAssetCreationRequest.forAsset()
      // 不设的话 Photos 会用文件里的时间，视频可能沉到时间线深处。
      request.creationDate = Date()
      let options = PHAssetResourceCreationOptions()
      options.originalFilename = url.lastPathComponent
      options.uniformTypeIdentifier = "public.mpeg-4"
      options.shouldMoveFile = false
      request.addResource(with: .video, fileURL: url, options: options)
      assetIdentifier = request.placeholderForCreatedAsset?.localIdentifier ?? ""

      // 只有确实拿到了新建 asset 的占位符，才能加进相册。
      guard let title = album, !title.isEmpty,
            let placeholder = request.placeholderForCreatedAsset
      else { return }

      if let existing = existingAlbum,
         let collection = PHAssetCollectionChangeRequest(for: existing) {
        collection.addAssets([placeholder] as NSArray)
        albumAdded = true
      } else if let created = self.makeAlbum(title: title) {
        created.addAssets([placeholder] as NSArray)
        albumAdded = true
      }
    }) { success, error in
      DispatchQueue.main.async {
        guard success else {
          let nsError = error as NSError?
          // 3305 = PHPhotosErrorNotEnoughSpace，640 = NSFileWriteOutOfSpaceError。
          let outOfSpace = nsError?.code == 3305 || nsError?.code == 640
          result([
            "status": outOfSpace ? "noSpace" : "failed",
            "message": nsError?.localizedDescription ?? "未知错误",
          ])
          return
        }
        // 回查一次：success 只代表变更块没抛错，asset 是否真的在库里要查。
        if !assetIdentifier.isEmpty {
          let found = PHAsset.fetchAssets(
            withLocalIdentifiers: [assetIdentifier],
            options: nil
          )
          if found.count == 0 {
            result([
              "status": "failed",
              "message": "系统没有保存这段视频，请检查相册权限后重试",
            ])
            return
          }
        }
        let deniedAlbum = albumAdded == false && authorization == .limited
        result([
          "status": deniedAlbum ? "limited" : "saved",
          "assetId": assetIdentifier,
        ])
      }
    }
  }

  /// 找同名相册。找不到返回 nil，由调用方在 change block 里新建。
  private func findAlbum(title: String) -> PHAssetCollection? {
    let options = PHFetchOptions()
    options.predicate = NSPredicate(format: "title = %@", title)
    let result = PHAssetCollection.fetchAssetCollections(
      with: .album,
      subtype: .albumRegular,
      options: options
    )
    return result.firstObject
  }

  private func makeAlbum(title: String) -> PHAssetCollectionChangeRequest? {
    PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
  }
}
