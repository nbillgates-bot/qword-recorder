import Flutter
import StoreKit

/// 内购桥接。用 StoreKit 2（iOS 15 起，本 App 最低就是 15）。
///
/// 为什么不用 StoreKit 1：订阅的到期时间、自动续期、退款撤销都以 App Store
/// 的交易为准。StoreKit 1 的事务里没有这些字段，只能按档位天数从购买时刻本地
/// 推算，续订不续上、退款不收回，正式收费后对不上账。
///
/// 三条规矩：
///   1. `Transaction.currentEntitlements` 是权益的唯一真相，启动和恢复购买后读它；
///   2. `Transaction.updates` 常驻监听，续期、退款、家庭共享变更实时推过来；
///   3. 每个事务都要 `finish()`，否则下次启动会被反复重放。
///
/// 没有服务端，所以只认 `VerificationResult.verified`：签名不是 App Store 签的
/// 一律当失败处理，不给权益。
///
/// 事件格式（`recorder/iap/events`，type 恒为 "iap"）：
///   status: pending / purchased / restored / updated / canceled / failed
///           / revoked / expired / restoreFinished
///   带到期时间的会同时给 `expiresAt`（ISO8601，UTC）。
final class StoreKitBridge: NSObject {
  private let methodChannel: FlutterMethodChannel
  private var eventSink: FlutterEventSink?
  private var updatesTask: Task<Void, Never>?

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(name: "recorder/iap", binaryMessenger: messenger)
    super.init()
  }

  func attach() {
    methodChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      self.handle(call, result: result)
    }
    // 常驻监听：续订、退款、换机恢复都从这里进来。
    updatesTask = Task.detached { [weak self] in
      for await update in Transaction.updates {
        guard let self = self else { return }
        await self.process(update, status: "updated")
      }
    }
  }

  func attachEvents(_ channel: FlutterEventChannel) {
    channel.setStreamHandler(self)
  }

  // MARK: - 方法通道

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAvailable":
      result(AppStore.canMakePayments)
    case "queryProducts":
      let ids = (call.arguments as? [String]) ?? []
      Task { [weak self] in
        let list = await self?.queryProducts(ids: ids) ?? []
        self?.reply(result, list)
      }
    case "buy":
      guard let id = call.arguments as? String else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少商品 ID", details: nil))
        return
      }
      Task { [weak self] in
        let error = await self?.buy(productId: id)
        self?.reply(result, error)
      }
    case "restore":
      Task { [weak self] in
        let entitlement = await self?.restore()
        self?.reply(result, entitlement)
      }
    case "currentEntitlement":
      Task { [weak self] in
        let entitlement = await self?.readEntitlement()
        self?.reply(result, entitlement)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// FlutterResult 必须在主线程回。
  private func reply(_ result: @escaping FlutterResult, _ value: Any?) {
    if Thread.isMainThread {
      result(value)
    } else {
      DispatchQueue.main.async { result(value) }
    }
  }

  // MARK: - 商品与购买

  private func queryProducts(ids: [String]) async -> [[String: Any]] {
    guard !ids.isEmpty else { return [] }
    do {
      let products = try await Product.products(for: ids)
      return products.map { product in
        [
          "id": product.id,
          // displayPrice 已经是本地化货币格式（¥ / $ 都正确），前端不再拼。
          "price": product.displayPrice,
          "rawPrice": NSDecimalNumber(decimal: product.price).doubleValue,
        ]
      }
    } catch {
      debugPrint("查询订阅商品失败：\(error)")
      return []
    }
  }

  /// 返回非 nil 表示请求没能发出去的 FlutterError；购买结果走事件流。
  private func buy(productId: String) async -> Any? {
    let products: [Product]
    do {
      products = try await Product.products(for: [productId])
    } catch {
      return FlutterError(
        code: "QUERY_FAILED",
        message: "查询不到商品 \(productId)：\(error.localizedDescription)",
        details: nil
      )
    }
    guard let product = products.first else {
      return FlutterError(code: "NOT_FOUND", message: "未找到商品 \(productId)", details: nil)
    }

    emit(["type": "iap", "status": "pending", "productId": productId])
    do {
      switch try await product.purchase() {
      case .success(let verification):
        await process(verification, status: "purchased")
      case .userCancelled:
        emit(["type": "iap", "status": "canceled", "productId": productId])
      case .pending:
        // 等家长批准 / 待支付：结果之后从 Transaction.updates 回来。
        emit(["type": "iap", "status": "pending", "productId": productId])
      @unknown default:
        return FlutterError(code: "UNKNOWN", message: "未知的购买结果", details: nil)
      }
    } catch {
      emit([
        "type": "iap",
        "status": "failed",
        "productId": productId,
        "message": error.localizedDescription,
      ])
    }
    return nil
  }

  // MARK: - 恢复与权益

  private func restore() async -> Any? {
    do {
      // 拉起系统登录与同步。用户取消也会抛错，所以这里只记录、不当作购买失败。
      try await AppStore.sync()
    } catch {
      debugPrint("恢复购买同步失败：\(error)")
      emit(["type": "iap", "status": "restoreFinished", "active": false])
      return nil
    }
    let entitlement = await readEntitlement()
    if let entitlement = entitlement {
      emit([
        "type": "iap",
        "status": "restored",
        "productId": entitlement["productId"] ?? "",
        "expiresAt": entitlement["expiresAt"] ?? "",
      ])
    }
    emit([
      "type": "iap",
      "status": "restoreFinished",
      "active": entitlement != nil,
    ])
    return entitlement
  }

  /// 当前有效订阅。nil 表示确实没有（已过期或已退款）。
  private func readEntitlement() async -> [String: Any]? {
    for await item in Transaction.currentEntitlements {
      guard case .verified(let transaction) = item else { continue }
      guard transaction.revocationDate == nil else { continue }
      guard let expires = transaction.expirationDate, expires > Date() else { continue }
      return [
        "productId": transaction.productID,
        "expiresAt": Self.iso(expires),
      ]
    }
    return nil
  }

  private func process(_ update: VerificationResult<Transaction>, status: String) async {
    switch update {
    case .verified(let transaction):
      // 先 finish，避免下次启动重放同一笔。
      await transaction.finish()
      if transaction.revocationDate != nil {
        emit(["type": "iap", "status": "revoked", "productId": transaction.productID])
        return
      }
      guard let expires = transaction.expirationDate, expires > Date() else {
        emit(["type": "iap", "status": "expired", "productId": transaction.productID])
        return
      }
      emit([
        "type": "iap",
        "status": status,
        "productId": transaction.productID,
        "expiresAt": Self.iso(expires),
      ])
    case .unverified(_, let error):
      emit([
        "type": "iap",
        "status": "failed",
        "message": "交易校验未通过：\(error.localizedDescription)",
      ])
    }
  }

  private static let isoFormatter = ISO8601DateFormatter()

  private static func iso(_ date: Date) -> String {
    isoFormatter.string(from: date)
  }

  private func emit(_ payload: [String: Any]) {
    if Thread.isMainThread {
      eventSink?(payload)
    } else {
      DispatchQueue.main.async { [weak self] in self?.eventSink?(payload) }
    }
  }
}

extension StoreKitBridge: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = eventSink
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}
