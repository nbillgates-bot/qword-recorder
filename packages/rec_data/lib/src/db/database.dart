import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(tables: [RecordingRows, Operators, AppSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// 打开设备上的数据库文件。文件名固定，升级时通过 schemaVersion 迁移。
  static Future<AppDatabase> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'recorder.sqlite'));
    return AppDatabase(_openConnection(file));
  }

  /// 内存数据库：单元测试和预览用。
  factory AppDatabase.memory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          // 检索性能：单号、时间、类型是最常用的过滤字段。
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_recording_rows_tracking '
            'ON recording_rows(tracking_no)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_recording_rows_started '
            'ON recording_rows(started_at)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_recording_rows_kind '
            'ON recording_rows(kind)',
          );
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// 读取一个键值设置。
  Future<String?> readSetting(String key) async {
    final row = await (select(appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> writeSetting(String key, String value) =>
      into(appSettings).insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );
}

LazyDatabase _openConnection(File file) => LazyDatabase(() async {
      file.parent.createSync(recursive: true);
      return NativeDatabase.createInBackground(file);
    });
