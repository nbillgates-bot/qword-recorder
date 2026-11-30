import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rec_ui/rec_ui.dart';

import '../l10n/strings_ext.dart';

/// 统一处理加载中 / 失败 / 有数据三种状态，页面只写 data 分支。
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (_, _) => RecErrorView(
          title: context.s.loadFailed,
          action: onRetry == null
              ? null
              : RecButton(
                  label: context.s.retry,
                  variant: RecButtonVariant.secondary,
                  onPressed: onRetry,
                ),
        ),
      );
}
