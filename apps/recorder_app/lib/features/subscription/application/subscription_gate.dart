import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import 'subscription_controller.dart';

/// 会员能力的唯一入口。保存到相册、分享等付费能力都必须走这里，
/// 不要在页面里各写一份「判断 + 跳订阅页」的逻辑。
///
/// 已订阅：直接返回 true，原操作继续。
/// 未订阅：跳订阅页；买成返回 true，取消或返回返回 false，原操作中止。
Future<bool> ensureSubscribed(BuildContext context, WidgetRef ref) async {
  if (ref.read(isSubscribedProvider)) return true;
  final bought = await context.push<bool>(AppRoutes.paywall);
  return bought == true;
}
