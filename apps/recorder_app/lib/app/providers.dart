import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rec_core/rec_core.dart';
import 'package:rec_data/rec_data.dart';
import 'package:rec_recorder/rec_recorder.dart';

import '../l10n/app_strings.dart';
import 'demo_seed.dart';

/// 全局依赖注入点。替换实现（SQLite、真实录制器）只改这里，页面不动。

final clockProvider = Provider<Clock>((_) => DateTime.now);

/// 数据库实例。在 main() 里初始化后覆盖，测试与预览可注入内存库。
final databaseProvider = Provider<AppDatabase>((ref) {
  throw StateError('databaseProvider 必须在启动时覆盖');
});

/// 本机 Documents 目录的绝对路径。启动时由 main 覆写。
///
/// 录像文件的位置一律按「相对 Documents」保存（见 rec_core 的 media_path），
/// 因为 iOS 每次安装/更新都会换容器 UUID，存绝对路径的话老录像升级后就找不到了。
/// 只有 `toPersistentPath` / `resolveMediaPath` 需要它，别的地方不要直接用。
final documentsPathProvider = Provider<String>((ref) => '');

/// 设备 ID。首次启动时生成并持久化，后续同一台设备保持不变，
/// 用于多设备同步时区分数据来源。
/// 设备 ID：异步读取。需要同步值的地方用 `.valueOrNull ?? 'local-device'`。
final deviceIdProvider = FutureProvider<String>((ref) async {
  final db = ref.watch(databaseProvider);
  const key = 'deviceId';
  final existing = await db.readSetting(key);
  if (existing != null && existing.isNotEmpty) return existing;
  final created = const IdGenerator().next();
  await db.writeSetting(key, created);
  return created;
});

/// 当前打包员名字。持久化在设置表里，重启后保留。
class OperatorNameNotifier extends Notifier<String> {
  @override
  String build() {
    final db = ref.watch(databaseProvider);
    // 同步返回默认值，真实值在首次读取后覆盖。
    _load(db);
    return AppStrings.zh.defaultOperatorName;
  }

  Future<void> _load(AppDatabase db) async {
    final saved = await db.readSetting('operatorName');
    if (saved != null && saved.isNotEmpty && saved != state) state = saved;
  }

  Future<void> rename(String value) async {
    final name = value.trim();
    if (name.isEmpty) return;
    state = name;
    await ref.read(databaseProvider).writeSetting('operatorName', name);
  }
}

final operatorNameProvider =
    NotifierProvider<OperatorNameNotifier, String>(OperatorNameNotifier.new);

/// 开发阶段的模拟扫码入口：只有假录制器时才有值，真机上为 null，按钮自动隐藏。
final demoScanProvider = Provider<void Function()?>((ref) {
  final recorder = ref.watch(recorderProvider);
  return recorder is FakeRecorder
      ? () => recorder.simulateScan(randomDemoTrackingNo())
      : null;
});

/// 录像仓库：SQLite 实现。首次启动时灌入演示数据，方便看到界面效果；
/// 后续接正式版本时删掉 seed 即可。
final recordingRepositoryProvider = Provider<RecordingRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final deviceId = ref.watch(deviceIdProvider).value ?? 'local-device';
  final repo = DriftRecordingRepository(
    db,
    deviceId: deviceId,
    clock: ref.watch(clockProvider),
    documentsPath: ref.watch(documentsPathProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

final recorderProvider = Provider<Recorder>((ref) {
  final recorder = PlatformRecorder(clock: ref.watch(clockProvider));
  ref.onDispose(recorder.dispose);
  return recorder;
});

/// 平台层提供的相机预览纹理。拿不到时（如网页、未实现平台）返回 null，
/// 预览区会自动退回占位画面。
final previewTextureProvider = FutureProvider<int?>((ref) async {
  try {
    final id = await const MethodChannel('recorder/preview')
        .invokeMethod<int>('getTextureId');
    return id;
  } on Object {
    return null;
  }
});

/// 请求相机权限，返回是否已授权。
Future<bool> requestCameraPermission() async {
  try {
    final granted = await const MethodChannel('recorder/preview')
        .invokeMethod<bool>('requestCameraPermission');
    return granted ?? false;
  } on Object {
    return false;
  }
}

final searchRecordingsProvider = Provider<SearchRecordings>(
  (ref) => SearchRecordings(ref.watch(recordingRepositoryProvider)),
);

final dashboardStatsUseCaseProvider = Provider<GetDashboardStats>(
  (ref) => GetDashboardStats(
    ref.watch(recordingRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 仓库数据变化的信号。值是递增计数而不是 void：每次变化值都不同，
/// 依赖它的 Provider 才一定会重算。
final recordingChangesProvider = StreamProvider<int>((ref) {
  var count = 0;
  return ref
      .watch(recordingRepositoryProvider)
      .watchChanges()
      .map((_) => ++count);
});

/// 安装包版本号（pubspec 的 version 会写进 Info.plist / build.gradle）。
/// 取不到时返回空串——单元测试等没有插件的环境不该因此报错。
final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  } on Object {
    return '';
  }
});

/// 设备存储。真实值后续由平台通道读取，现在先用固定的演示数据。
final deviceStorageProvider = FutureProvider<StorageSnapshot>(
  (_) async => const StorageSnapshot(
    totalBytes: 128 * 1024 * 1024 * 1024,
    freeBytes: 46 * 1024 * 1024 * 1024,
  ),
);
