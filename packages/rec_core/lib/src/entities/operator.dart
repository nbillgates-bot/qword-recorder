import '../sync/sync_meta.dart';

/// 打包员。名字会烧进视频水印，也用于团队统计。
final class Operator {
  const Operator({
    required this.meta,
    required this.name,
    this.isActive = true,
  });

  final SyncMeta meta;
  final String name;
  final bool isActive;

  String get id => meta.id;

  Operator copyWith({SyncMeta? meta, String? name, bool? isActive}) => Operator(
        meta: meta ?? this.meta,
        name: name ?? this.name,
        isActive: isActive ?? this.isActive,
      );
}
