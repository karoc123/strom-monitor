import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/settings/data/settings_repository.dart';

/// Database Manager handling SQLite creation, indexes, and connection lifecycle.
class AppDatabase {
  static const String dbName = 'strommonitor.db';
  static const int dbVersion = 4;

  static final AppDatabase instance = AppDatabase._internal();

  final bool _isInMemory;

  /// Resolves the battery that readings recorded before schema version 3
  /// belong to.
  final Future<String?> Function() _legacyDeviceIdResolver;
  Database? _db;

  AppDatabase({
    bool inMemory = false,
    Future<String?> Function()? legacyDeviceIdResolver,
  }) : _isInMemory = inMemory,
       _legacyDeviceIdResolver =
           legacyDeviceIdResolver ?? _pairedDeviceFromSettings;

  AppDatabase._internal({bool inMemory = false}) : this(inMemory: inMemory);

  static Future<String?> _pairedDeviceFromSettings() async {
    final settingsRepo = await SettingsRepository.create();
    return settingsRepo.loadSettings().targetDeviceMac;
  }

  factory AppDatabase.inMemory() => AppDatabase._internal(inMemory: true);

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    if (_isInMemory) {
      return openDatabase(
        inMemoryDatabasePath,
        version: dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, dbName);

    return openDatabase(
      path,
      version: dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp INTEGER NOT NULL UNIQUE,
        soc INTEGER NOT NULL,
        voltage REAL NOT NULL,
        current REAL NOT NULL,
        power REAL NOT NULL,
        cell_voltage_1 REAL,
        cell_voltage_2 REAL,
        cell_voltage_3 REAL,
        cell_voltage_4 REAL,
        temp_bms REAL,
        temp_cells REAL,
        cycles INTEGER,
        solar_power REAL,
        solar_yield_today REAL,
        solar_voltage REAL,
        solar_current REAL,
        solar_state INTEGER,
        device_id TEXT,
        dcdc_state INTEGER,
        dcdc_input_voltage REAL,
        dcdc_output_voltage REAL,
        dcdc_output_current REAL
      );
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_readings_timestamp ON readings(timestamp);
    ''');
    await _createDeviceIndex(db);
  }

  static Future<void> _createDeviceIndex(Database db) {
    return db.execute('''
      CREATE INDEX IF NOT EXISTS idx_readings_device_timestamp
      ON readings(device_id, timestamp);
    ''');
  }

  /// Upgrades the schema to version 3: readings become scoped to a battery.
  /// Existing readings are assigned to [legacyDeviceId], the battery that
  /// was configured while they were recorded.
  static Future<void> migrateToV3(Database db, String? legacyDeviceId) async {
    await db.execute('ALTER TABLE readings ADD COLUMN device_id TEXT;');
    await _createDeviceIndex(db);
    if (legacyDeviceId != null) {
      await db.update('readings', {'device_id': legacyDeviceId});
    }
  }

  /// Upgrades the schema to version 4: readings gain the telemetry of a
  /// Victron DC-DC charger.
  static Future<void> migrateToV4(Database db) async {
    await db.execute('ALTER TABLE readings ADD COLUMN dcdc_state INTEGER;');
    await db.execute(
      'ALTER TABLE readings ADD COLUMN dcdc_input_voltage REAL;',
    );
    await db.execute(
      'ALTER TABLE readings ADD COLUMN dcdc_output_voltage REAL;',
    );
    await db.execute(
      'ALTER TABLE readings ADD COLUMN dcdc_output_current REAL;',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE readings ADD COLUMN solar_power REAL;');
      await db.execute(
        'ALTER TABLE readings ADD COLUMN solar_yield_today REAL;',
      );
      await db.execute('ALTER TABLE readings ADD COLUMN solar_voltage REAL;');
      await db.execute('ALTER TABLE readings ADD COLUMN solar_current REAL;');
      await db.execute('ALTER TABLE readings ADD COLUMN solar_state INTEGER;');
    }
    if (oldVersion < 3) {
      await migrateToV3(db, await _legacyDeviceIdResolver());
    }
    if (oldVersion < 4) {
      await migrateToV4(db);
    }
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
