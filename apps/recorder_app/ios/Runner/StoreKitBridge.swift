import Flutter
import StoreKit

/// 内购桥接。用 StoreKit 1（iOS 13 起全支持），不用 in_app_purchase 插件。
///
/// 为什么自己写：官方插件的新版本头文件用了 Xcode 15 才有的 `visionos` 平台宏，
/// 旧版本又要求 iOS 17.4 SDK 的 StoreKit 2 接口，两端夹住后本地无法编译。
/// 订阅只需要「查商品 / 买 / 恢复 / 收结果」四件事，StoreKit 1 完全够用。
///
/// 一条已知限制：StoreKit 1 的事务里没有到期时间，这里按档位天数从购买时刻
/// 推算（与 Dart 侧同一套规则）。真实到期以 App Store 收据为准，续订/退款的
/// 精确对齐要靠服务端校验，当前版本没有服务端。
final class StoreKitBridge: NSObject {
  private let methodChannel: FlutterMethodChannel
  private var eventChannel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?
  private var products: [String: SKProduct] = [:]

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(name: "recorder/iap", binaryMessenger: messenger)
    super.init()
  }

  func attach() {
    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    SKPaymentQueue.default().add(self)
  }

  func attachEvents(_ channel: FlutterEventChannel) {
    eventChannel = channel
    channel.setStreamHandler(self)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAvailable":
      result(SKPaymentQueue.canMakePayments())
    case "queryProducts":
      let ids = (call.arguments as? [String]) ?? []
      queryProducts(ids: Set(ids), result: result)
    case "buy":
      guard let id = call.arguments as? String else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少商品 ID", details: nil))
        return
      }
      buy(productId: id, result: result)
    case "restore":
      SKPaymentQueue.default().restoreCompletedTransactions()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func queryProducts(ids: Set<String>, result: @escaping FlutterResult) {
    guard !ids.isEmpty else {
      result([Any]())
      return
    }
    let request = SKProductsRequest(productIdentifiers: ids)
    let delegate = ProductsDelegate { [weak self] response in
      guard let self = self else {
        result([Any]())
        return
      }
      var list: [[String: Any]] = []
      for p in response.products {
        self.products[p.productIdentifier] = p
        list.append([
          "id": p.productIdentifier,
          "price": self.priceLabel(for: p),
          "rawPrice": p.price.doubleValue,
        ])
      }
      result(list)
    }
    // SKProductsRequest 不持有 delegate，必须自己保活到回调结束。
    pendingDelegate = delegate
    request.delegate = delegate
    request.start()
  }

  private var pendingDelegate: ProductsDelegate?

  /// 价格文案：优先用商店给的本地化格式（¥ / $ 会自动正确）。
  private func priceLabel(for product: SKProduct) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.locale = product.priceLocale
    return f.string(from: product.price) ?? "\(product.price)"
  }

  private func buy(productId: String, result: @escaping FlutterResult) {
    if let product = products[productId] {
      SKPaymentQueue.default().add(SKPayment(product: product))
      result(nil)
      return
    }
    // 商品还没查过就先查一次再下单。
    let request = SKProductsRequest(productIdentifiers: [productId])
    let delegate = ProductsDelegate { [weak self] response in
      guard let self = self, let product = response.products.first else {
        result(FlutterError(code: "NOT_FOUND", message: "未找到商品 \(productId)", details: nil))
        return
      }
      self.products[productId] = product
      SKPaymentQueue.default().add(SKPayment(product: product))
      result(nil)
    }
    pendingDelegate = delegate
    request.delegate = delegate
    request.start()
  }

  private func emit(_ payload: [String: Any]) {
    if Thread.isMainThread {
      eventSink?(payload)
    } else {
      DispatchQueue.main.async { [weak self] in self?.eventSink?(payload) }
    }
  }
}

extension StoreKitBridge: SKPaymentTransactionObserver {
  func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
    for t in transactions {
      let id = t.payment.productIdentifier
      switch t.transactionState {
      case .purchasing:
        emit(["type": "iap", "status": "pending", "productId": id])
      case .purchased, .restored:
        emit(["type": "iap", "status": t.transactionState == .restored ? "restored" : "purchased",
              "productId": id])
        // 必须 finish，否则这笔交易会在下次启动时反复推回来。
        queue.finishTransaction(t)
      case .failed:
        let code = (t.error as NSError?)?.localizedDescription ?? ""
        emit(["type": "iap", "status": "failed", "productId": id, "message": code])
        queue.finishTransaction(t)
      case .deferred:
        emit(["type": "iap", "status": "pending", "productId": id])
      @unknown default:
        break
      }
    }
  }

  func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {
    emit(["type": "iap", "status": "restoreFinished"])
  }

  func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: Error) {
    emit(["type": "iap", "status": "failed", "message": error.localizedDescription])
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

/// 一次性接住 SKProductsRequest 的回调。请求对象不持有 delegate，
/// 所以由 StoreKitBridge 通过 pendingDelegate 保活。
private final class ProductsDelegate: NSObject, SKProductsRequestDelegate {
  init(_ onResponse: @escaping (SKProductsResponse) -> Void) {
    self.onResponse = onResponse
  }

  private let onResponse: (SKProductsResponse) -> Void

  func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
    onResponse(response)
  }

  func request(_ request: SKRequest, didFailWithError error: Error) {
    onResponse(SKProductsResponse())
  }
}
