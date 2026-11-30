/// 失败的类别。UI 根据类别决定提示文案和是否可重试，不直接展示异常文本。
enum FailureCode {
  notFound,
  storageFull,
  permissionDenied,
  io,
  network,
  invalidInput,
  unknown,
}

final class AppFailure {
  const AppFailure(this.code, [this.message, this.cause]);

  final FailureCode code;

  /// 给开发者看的说明，不直接展示给用户。
  final String? message;
  final Object? cause;

  @override
  String toString() => 'AppFailure($code, $message)';
}

/// 领域层统一返回类型：调用方必须显式处理成功和失败两种情况。
sealed class Result<T> {
  const Result();

  bool get isOk => this is Ok<T>;

  T? get valueOrNull => switch (this) {
        Ok<T>(:final value) => value,
        Err<T>() => null,
      };

  R when<R>({
    required R Function(T value) ok,
    required R Function(AppFailure failure) err,
  }) =>
      switch (this) {
        Ok<T>(:final value) => ok(value),
        Err<T>(:final failure) => err(failure),
      };

  Result<R> map<R>(R Function(T value) transform) => switch (this) {
        Ok<T>(:final value) => Ok(transform(value)),
        Err<T>(:final failure) => Err(failure),
      };
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.failure);

  final AppFailure failure;
}
