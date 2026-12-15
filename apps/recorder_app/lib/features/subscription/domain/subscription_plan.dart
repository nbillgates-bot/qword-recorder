/// 订阅档位。商品 ID 必须与 App Store Connect / Google Play 后台配置一致，
/// 改这里的同时要去后台建同名商品，否则查询不到、买不了。
enum SubscriptionPlan {
  monthly('cn.recorder.recorderApp.pro.monthly', 30),
  quarterly('cn.recorder.recorderApp.pro.quarterly', 90),
  yearly('cn.recorder.recorderApp.pro.yearly', 365);

  const SubscriptionPlan(this.productId, this.days);

  final String productId;

  /// 本地判定有效期用的天数。真实到期时间以 App Store 的收据为准，
  /// 这里只是没有服务端校验时的保守估计。
  final int days;

  static SubscriptionPlan? fromProductId(String id) {
    for (final p in values) {
      if (p.productId == id) return p;
    }
    return null;
  }

  static const allProductIds = {
    'cn.recorder.recorderApp.pro.monthly',
    'cn.recorder.recorderApp.pro.quarterly',
    'cn.recorder.recorderApp.pro.yearly',
  };
}
