String _two(int v) => v.toString().padLeft(2, '0');

/// 时长格式化：不足 1 小时为 mm:ss，否则 h:mm:ss。负数按 0 处理。
String formatDuration(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

/// 列表里的时间（本地时区）：今年内为 MM-dd HH:mm，跨年加上年份。
String formatShortDateTime(DateTime t, {DateTime? now}) {
  final l = t.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  final md = '${_two(l.month)}-${_two(l.day)} ${_two(l.hour)}:${_two(l.minute)}';
  return l.year == n.year ? md : '${l.year}-$md';
}

/// 水印和详情页用的完整时间（本地时区）：yyyy-MM-dd HH:mm:ss。
String formatFullDateTime(DateTime t) {
  final l = t.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)} '
      '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
}

/// 只到日的日期（本地时区）：yyyy-MM-dd。订阅有效期这类到期日用它。
String formatDate(DateTime t) {
  final l = t.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)}';
}

/// 文件大小格式化，按 1024 进位，保留 1 位小数（B 不保留）。
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  if (bytes <= 0) return '0 B';
  var value = bytes.toDouble();
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  return i == 0 ? '$bytes B' : '${value.toStringAsFixed(1)} ${units[i]}';
}

/// 单号规范化：去掉所有空白和连字符，字母转大写。
/// 扫码枪、摄像头、手输三种来源都要先经过这里，检索才能命中。
String normalizeTrackingNo(String raw) =>
    raw.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();

/// 单号是否看起来有效：8~32 位字母数字。只做粗校验，不判断快递公司。
bool isPlausibleTrackingNo(String normalized) =>
    RegExp(r'^[A-Z0-9]{8,32}$').hasMatch(normalized);
