import 'package:rec_core/rec_core.dart';

/// 在 FutureProvider 里把 Result 转成 AsyncValue：失败时抛出 AppFailure，
/// 由 AsyncValueView 统一展示错误。
extension ResultUnwrap<T> on Result<T> {
  T unwrapOrThrow() => when(ok: (v) => v, err: (f) => throw f);
}
