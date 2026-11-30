import 'package:drift/drift.dart';

/// 录像表。字段与 `Recording` 实体一一对应，可同步字段（id / deviceId /
/// createdAt / updatedAt / deletedAt / version）单独列出，便于后续上云同步。
class RecordingRows extends Table {
  TextColumn get id => text()();
  TextColumn get trackingNo => text()();
  TextColumn get orderNo => text().nullable()();
  TextColumn get kind => text()();

  /// UTC 微秒时间戳。SQLite 存整数，跨时区、跨平台一致。
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer()();
  TextColumn get operatorId => text()();
  TextColumn get stationId => text().nullable()();
  TextColumn get linkedRecordingId => text().nullable()();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();

  /// JSON 数组，元素是各分段文件的 SHA-256。
  TextColumn get segmentHashes => text().withDefault(const Constant('[]'))();
  IntColumn get weightGrams => integer().nullable()();

  /// JSON 数组，元素是标签。
  TextColumn get tags => text().withDefault(const Constant('[]'))();

  /// JSON 数组，元素是存储位置的序列化结果。
  TextColumn get locations => text().withDefault(const Constant('[]'))();

  // 同步字段
  TextColumn get deviceId => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 打包员表。
class Operators extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get deviceId => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 简单键值表：当前打包员、设置等设备级状态。
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

