import 'dart:async';

import 'package:flutter/widgets.dart';

/// 按固定间隔重建子树，传入当前时间。实时时钟、录制计时共用，
/// 避免每个组件各自管理 Timer。
class RecTickerBuilder extends StatefulWidget {
  const RecTickerBuilder({
    super.key,
    required this.builder,
    this.interval = const Duration(seconds: 1),
  });

  final Widget Function(BuildContext context, DateTime now) builder;
  final Duration interval;

  @override
  State<RecTickerBuilder> createState() => _RecTickerBuilderState();
}

class _RecTickerBuilderState extends State<RecTickerBuilder> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.interval, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}
