import 'package:sqflite/sqflite.dart';

import 'app_database.dart';
import 'models/battery_reading.dart';

/// Data Access Object for battery telemetry readings.
///
/// Every battery has its own history: reads, inserts and [clearAll] only
/// affect readings of [deviceId] (`null` = no battery configured).
class ReadingDao {
  final AppDatabase? _appDatabase;
  final Database? _directDb;

  /// Identifier (MAC) of the battery whose history this DAO accesses.
  final String? deviceId;

  ReadingDao(AppDatabase appDatabase, {this.deviceId})
    : _appDatabase = appDatabase,
      _directDb = null;

  /// Creates a [ReadingDao] bound directly to a [Database] instance.
  ReadingDao.fromDatabase(Database db, {this.deviceId})
    : _directDb = db,
      _appDatabase = null;

  static const String table = 'readings';

  String get _deviceWhere =>
      deviceId == null ? 'device_id IS NULL' : 'device_id = ?';

  List<Object?> get _deviceArgs => [?deviceId];

  Map<String, dynamic> _toRow(BatteryReading reading) => {
    ...reading.toMap(),
    'device_id': deviceId,
  };

  Future<Database> _getDb() async {
    final direct = _directDb;
    if (direct != null) {
      return direct;
    }
    return _appDatabase!.database;
  }

  /// Inserts a single [BatteryReading].
  Future<int> insertReading(BatteryReading reading) async {
    final db = await _getDb();
    return db.insert(
      table,
      _toRow(reading),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Inserts a batch of [BatteryReading] items, ignoring duplicate timestamps.
  Future<void> insertReadingsBatch(List<BatteryReading> readings) async {
    if (readings.isEmpty) return;

    final db = await _getDb();
    final batch = db.batch();
    for (final reading in readings) {
      batch.insert(
        table,
        _toRow(reading),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Retrieves the latest saved [BatteryReading].
  Future<BatteryReading?> getLatestReading() async {
    final db = await _getDb();
    final maps = await db.query(
      table,
      where: _deviceWhere,
      whereArgs: _deviceArgs,
      orderBy: 'timestamp DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return BatteryReading.fromMap(maps.first);
  }

  /// Retrieves all readings between [startTimestampMs] and [endTimestampMs] inclusive.
  Future<List<BatteryReading>> getReadingsBetween(
    int startTimestampMs,
    int endTimestampMs,
  ) async {
    final db = await _getDb();
    final maps = await db.query(
      table,
      where: '$_deviceWhere AND timestamp >= ? AND timestamp <= ?',
      whereArgs: [..._deviceArgs, startTimestampMs, endTimestampMs],
      orderBy: 'timestamp ASC',
    );
    return maps.map(BatteryReading.fromMap).toList();
  }

  /// Retrieves all readings (optionally limited by [limit]).
  Future<List<BatteryReading>> getAllReadings({int? limit}) async {
    final db = await _getDb();
    final maps = await db.query(
      table,
      where: _deviceWhere,
      whereArgs: _deviceArgs,
      orderBy: 'timestamp ASC',
      limit: limit,
    );
    return maps.map(BatteryReading.fromMap).toList();
  }

  /// Returns the total count of stored records.
  Future<int> countReadings() async {
    final db = await _getDb();
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $table WHERE $_deviceWhere',
      _deviceArgs,
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Deletes readings of all batteries older than [olderThanMs] timestamp.
  /// Returns the number of deleted records.
  Future<int> pruneOlderThan(int olderThanMs) async {
    final db = await _getDb();
    return db.delete(table, where: 'timestamp < ?', whereArgs: [olderThanMs]);
  }

  /// Clears all stored readings of this battery.
  Future<void> clearAll() async {
    final db = await _getDb();
    await db.delete(table, where: _deviceWhere, whereArgs: _deviceArgs);
  }
}
