/// 某一时刻的设备存储情况。由平台层读取，领域层只做计算。
final class StorageSnapshot {
  const StorageSnapshot({required this.totalBytes, required this.freeBytes});

  final int totalBytes;
  final int freeBytes;

  int get usedBytes => (totalBytes - freeBytes).clamp(0, totalBytes);

  double get usedRatio => totalBytes <= 0 ? 0 : usedBytes / totalBytes;
}

/// 给系统和其他 App 留出的空间，避免把手机录满导致录制中断。
const int defaultReserveBytes = 2 * 1024 * 1024 * 1024;

/// 按日均录制量估算还能录几天。没有历史数据时返回 null。
int? estimateRemainingDays({
  required int freeBytes,
  required int avgDailyBytes,
  int reserveBytes = defaultReserveBytes,
}) {
  if (avgDailyBytes <= 0) return null;
  final usable = freeBytes - reserveBytes;
  if (usable <= 0) return 0;
  return usable ~/ avgDailyBytes;
}
