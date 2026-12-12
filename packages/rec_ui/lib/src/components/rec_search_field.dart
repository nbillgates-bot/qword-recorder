import 'package:flutter/material.dart';

import '../theme/tokens_ext.dart';
import '../tokens/dimensions.dart';
import '../tokens/typography.dart';

/// 搜索框。传入 onScan 时右侧出现扫码按钮（扫面单查视频）。
class RecSearchField extends StatelessWidget {
  const RecSearchField({
    super.key,
    required this.hint,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onScan,
    this.scanTooltip,
    this.autofocus = false,
  });

  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onScan;
  final String? scanTooltip;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      style: AppTextStyles.mono.copyWith(color: c.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(
          Icons.search_rounded,
          size: AppIconSizes.md,
          color: c.textMuted,
        ),
        suffixIcon: onScan == null
            ? null
            : IconButton(
                tooltip: scanTooltip,
                onPressed: onScan,
                icon: Icon(
                  Icons.qr_code_scanner_rounded,
                  size: AppIconSizes.md,
                  color: c.brand,
                ),
              ),
      ),
    );
  }
}
