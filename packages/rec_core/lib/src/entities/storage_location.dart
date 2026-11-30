enum StorageKind {
  /// 录制它的手机或电脑本机。
  device,

  /// 局域网主机（卖家自己的电脑或 NAS）。
  lanHost,

  /// 卖家自己的网盘，如百度网盘。
  cloudDrive,
}

/// 视频文件的一个存放位置。同一段录像可以同时有多个位置。
final class StorageLocation {
  const StorageLocation({
    required this.kind,
    required this.uri,
    this.holderDeviceId,
    this.verifiedAt,
  });

  final StorageKind kind;

  /// 位置内的路径或标识，含义由 kind 决定。
  final String uri;

  /// 文件所在设备（kind 为 device 或 lanHost 时）。
  final String? holderDeviceId;

  /// 最近一次校验哈希一致的时间；null 表示尚未校验，不能据此清理本机文件。
  final DateTime? verifiedAt;

  bool get isVerified => verifiedAt != null;
}
