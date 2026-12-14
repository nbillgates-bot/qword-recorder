import 'dart:io';

import 'package:rec_core/rec_core.dart';

/// 清理结果：删了多少个文件、腾出多少字节。
final class CleanupReport {
  const CleanupReport({required this.files, required this.bytes});

  final int files;
  final int bytes;

  bool get isEmpty => files == 0;
}

/// 记录引用的所有本机文件，统一还原成绝对路径。
///
/// 相对路径和旧版本存下的绝对路径都能匹配上，否则清理会把正在用的录像当成垃圾。
Set<String> _referencedPaths(
  Iterable<Recording> recordings,
  String documentsPath,
) =>
    {
      for (final r in recordings)
        for (final l in r.locations)
          if (l.kind == StorageKind.device && l.uri.isNotEmpty)
            resolveMediaPath(l.uri, documentsPath),
    };

Future<CleanupReport> _scan(
  String documentsPath,
  Iterable<Recording> recordings, {
  required bool delete,
}) async {
  if (documentsPath.isEmpty) return const CleanupReport(files: 0, bytes: 0);
  final dir = Directory('$documentsPath/recordings');
  if (!await dir.exists()) return const CleanupReport(files: 0, bytes: 0);

  final referenced = _referencedPaths(recordings, documentsPath);
  var files = 0;
  var bytes = 0;
  await for (final entry in dir.list()) {
    if (entry is! File) continue;
    if (referenced.contains(entry.path)) continue;
    try {
      final size = await entry.length();
      if (delete) await entry.delete();
      files += 1;
      bytes += size;
    } on Object {
      // 正在被播放器占用的文件删不掉，下次再清即可。
    }
  }
  return CleanupReport(files: files, bytes: bytes);
}

/// 统计有多少可以清理的残留文件，用于在设置里告诉用户。
Future<CleanupReport> orphanSize({
  required String documentsPath,
  required Iterable<Recording> recordings,
}) =>
    _scan(documentsPath, recordings, delete: false);

/// 删除 `recordings/` 下没有任何记录引用的文件。
///
/// 这类文件的来源有两类，用户看到的都是"占空间但列表里没有"：
/// 1. 录制中途来电、切后台、程序被杀，AVAssetWriter 已经建了文件但没写完；
/// 2. 记录删除时文件被占用，删除失败，留下孤儿。
///
/// 只动 `recordings/` 目录内、且不被任何记录引用的文件。数据库、直播素材、
/// 用户导入的其他文件都不在范围内。
Future<CleanupReport> cleanOrphanRecordings({
  required String documentsPath,
  required Iterable<Recording> recordings,
}) =>
    _scan(documentsPath, recordings, delete: true);
