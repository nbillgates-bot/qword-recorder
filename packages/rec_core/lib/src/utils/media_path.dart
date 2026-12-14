/// 录像文件路径的归一化。
///
/// 数据库里存的是绝对路径，而 iOS 每次安装或更新 App 都会换一个新的容器
/// UUID（`/var/mobile/Containers/Data/Application/<UUID>/Documents/...`），
/// 老路径在升级后全部失效——录像文件其实还在，只是指向它的那根线断了。
/// 表现出来就是"更新一次程序，之前保存的录像就没了"。
///
/// 所以文件位置一律按**相对 Documents 的路径**存，读的时候用当前的 Documents
/// 目录拼回去。这里同时兼容已经存进去的旧绝对路径：识别出 `/Documents/`
/// 之后的部分，换成新容器下的同一位置。
library;

/// 相对路径的根标记。数据库里以它开头的 uri 表示"相对本机 Documents"。
const String documentsRelativePrefix = 'docs:';

/// 把绝对路径转成可长期保存的相对路径。
///
/// 不在 Documents 下的（比如演示数据、外部路径）原样返回，不去猜。
String toPersistentPath(String uri, String documentsPath) {
  if (uri.isEmpty) return uri;
  if (uri.startsWith(documentsRelativePrefix)) return uri;
  final marker = '$documentsPath/';
  if (!uri.startsWith(marker)) return uri;
  return '$documentsRelativePrefix${uri.substring(marker.length)}';
}

/// 把存下来的路径还原成本机当前可用的绝对路径。
///
/// 两种输入都要能吃：
/// - `docs:recordings/x.mp4` —— 新格式
/// - `/var/mobile/.../Documents/recordings/x.mp4` —— 旧版本存下的绝对路径，
///   App 更新后容器变了，必须重新拼。
String resolveMediaPath(String uri, String documentsPath) {
  if (uri.isEmpty) return uri;
  if (uri.startsWith(documentsRelativePrefix)) {
    return '$documentsPath/${uri.substring(documentsRelativePrefix.length)}';
  }
  // 旧数据：从 `/Documents/` 之后重新拼，绕开已经失效的容器 UUID。
  const documentsSegment = '/Documents/';
  final i = uri.indexOf(documentsSegment);
  if (i >= 0) {
    return '$documentsPath/${uri.substring(i + documentsSegment.length)}';
  }
  return uri;
}

/// 把任意来源的路径收敛成可长期保存的形式。
///
/// 与 [toPersistentPath] 的区别：不要求知道当时那个容器路径，只要路径里出现
/// `/Documents/` 就按它切开。老版本把完整绝对路径写进了数据库，升级后容器
/// UUID 变了；这里不依赖旧容器，直接从 `/Documents/` 之后取，一次就能修好。
String normalizeStoredPath(String uri) {
  if (uri.isEmpty) return uri;
  if (uri.startsWith(documentsRelativePrefix)) return uri;
  const documentsSegment = '/Documents/';
  final i = uri.indexOf(documentsSegment);
  if (i < 0) return uri;
  return '$documentsRelativePrefix${uri.substring(i + documentsSegment.length)}';
}
