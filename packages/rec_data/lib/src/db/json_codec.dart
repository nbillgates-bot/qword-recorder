import 'dart:convert';

import 'package:rec_core/rec_core.dart';

/// 数据库里用 JSON 文本存列表。这里集中处理编解码，
/// 避免各处写 `jsonEncode` 造成格式不一致。
String jsonEncodeStringList(List<String> values) => jsonEncode(values);

List<String> jsonDecodeStringList(String raw) {
  if (raw.isEmpty) return const [];
  final decoded = jsonDecode(raw);
  if (decoded is! List) return const [];
  return decoded.whereType<String>().toList();
}

/// 存储位置的序列化：{kind, uri, holderDeviceId, verifiedAt}。
String jsonEncodeStorageLocation(StorageLocation location) => jsonEncode({
      'kind': location.kind.name,
      'uri': location.uri,
      'holderDeviceId': location.holderDeviceId,
      'verifiedAt': location.verifiedAt?.toUtc().microsecondsSinceEpoch,
    });

StorageLocation jsonDecodeStorageLocation(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map) {
    return const StorageLocation(kind: StorageKind.device, uri: '');
  }
  final verified = decoded['verifiedAt'];
  return StorageLocation(
    kind: StorageKind.values.firstWhere(
      (k) => k.name == decoded['kind'],
      orElse: () => StorageKind.device,
    ),
    uri: decoded['uri'] as String? ?? '',
    holderDeviceId: decoded['holderDeviceId'] as String?,
    verifiedAt: verified is int
        ? DateTime.fromMicrosecondsSinceEpoch(verified, isUtc: true)
        : null,
  );
}
