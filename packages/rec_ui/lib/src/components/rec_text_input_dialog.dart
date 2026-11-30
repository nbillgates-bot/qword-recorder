import 'package:flutter/material.dart';

import 'rec_button.dart';

/// 单行输入弹窗。确定时返回去掉首尾空白的文字，取消或输入为空返回 null。
/// 文案由调用方传入，组件不含业务文字。
Future<String?> showRecTextInputDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? hint,
  String initialValue = '',
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _RecTextInputDialog(
        title: title,
        hint: hint,
        initialValue: initialValue,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
      ),
    );

class _RecTextInputDialog extends StatefulWidget {
  const _RecTextInputDialog({
    required this.title,
    required this.initialValue,
    required this.confirmLabel,
    required this.cancelLabel,
    this.hint,
  });

  final String title;
  final String? hint;
  final String initialValue;
  final String confirmLabel;
  final String cancelLabel;

  @override
  State<_RecTextInputDialog> createState() => _RecTextInputDialogState();
}

class _RecTextInputDialogState extends State<_RecTextInputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    Navigator.of(context).pop(text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(hintText: widget.hint),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          RecButton(
            label: widget.cancelLabel,
            variant: RecButtonVariant.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          RecButton(label: widget.confirmLabel, onPressed: _submit),
        ],
      );
}
