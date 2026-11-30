/// 录制时烧进画面的固定文字（每行一条）。
/// 时间戳每秒变化，由平台层逐帧绘制，不在这里拼。手机端和电脑端共用这一份规则。
List<String> buildWatermarkLines({
  required String trackingNo,
  required String kindLabel,
  required String operatorName,
  String? stationName,
}) =>
    [
      '$kindLabel  $trackingNo',
      if (stationName != null && stationName.isNotEmpty)
        '$operatorName · $stationName'
      else
        operatorName,
    ];

/// 特殊条码。打印出来贴在工位上，扫一下即执行对应动作。
abstract final class ScanCodes {
  /// 结束当前录制。
  static const stop = 'RECSTOP';
}
