import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Caché SQLite local y cola offline para sincronización posterior con la API.
class LocalDatabaseService {
  LocalDatabaseService({this.factoryOverride, this.databasePath});

  final DatabaseFactory? factoryOverride;
  final String? databasePath;
  Database? _database;

  static const int databaseVersion = 2;

  Future<Database?> get database async {
    if (kIsWeb) return null;
    _database ??= await _openDatabase();
    return _database;
  }

  Future<Database> _openDatabase() async {
    DatabaseFactory factory;
    if (factoryOverride != null) {
      factory = factoryOverride!;
    } else {
      try {
        factory = databaseFactory;
      } on StateError {
        sqfliteFfiInit();
        factory = databaseFactoryFfi;
      }
    }
    final resolvedPath =
        databasePath ??
        path.join(await factory.getDatabasesPath(), 'rodandoando_local.db');
    return factory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        singleInstance: databasePath == null,
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await _upgradeToVersion2(db);
          }
        },
      ),
    );
  }

  static Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE profile_cache '
      '(id INTEGER PRIMARY KEY, json TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE vehicle_cache '
      '(id INTEGER PRIMARY KEY, json TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE taller_cache '
      '(id INTEGER PRIMARY KEY, json TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE pending_bitacora '
      '(id INTEGER PRIMARY KEY AUTOINCREMENT, json TEXT NOT NULL, '
      'created_at TEXT NOT NULL, pending_sync INTEGER NOT NULL DEFAULT 1, '
      'synced INTEGER NOT NULL DEFAULT 0, region_id INTEGER, '
      'remote_id INTEGER, attempt_count INTEGER NOT NULL DEFAULT 0, '
      'last_error TEXT, updated_at TEXT NOT NULL)',
    );
  }

  static Future<void> _upgradeToVersion2(Database db) async {
    final tableExists = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='pending_bitacora'",
    );
    if (tableExists.isEmpty) {
      await db.execute(
        'CREATE TABLE pending_bitacora '
        '(id INTEGER PRIMARY KEY AUTOINCREMENT, json TEXT NOT NULL, '
        'created_at TEXT NOT NULL, pending_sync INTEGER NOT NULL DEFAULT 1, '
        'synced INTEGER NOT NULL DEFAULT 0, region_id INTEGER, '
        'remote_id INTEGER, attempt_count INTEGER NOT NULL DEFAULT 0, '
        'last_error TEXT, updated_at TEXT NOT NULL)',
      );
    } else {
      final columns = await db.rawQuery('PRAGMA table_info(pending_bitacora)');
      final names = columns.map((row) => row['name'] as String).toSet();
      final additions = <String, String>{
        'pending_sync': 'INTEGER NOT NULL DEFAULT 1',
        'synced': 'INTEGER NOT NULL DEFAULT 0',
        'region_id': 'INTEGER',
        'remote_id': 'INTEGER',
        'attempt_count': 'INTEGER NOT NULL DEFAULT 0',
        'last_error': 'TEXT',
        'updated_at': 'TEXT',
      };
      for (final entry in additions.entries) {
        if (!names.contains(entry.key)) {
          await db.execute(
            'ALTER TABLE pending_bitacora ADD COLUMN '
            '${entry.key} ${entry.value}',
          );
        }
      }
      await db.execute(
        "UPDATE pending_bitacora SET updated_at = created_at "
        "WHERE updated_at IS NULL",
      );
    }

    final tallerExists = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='taller_cache'",
    );
    if (tallerExists.isEmpty) {
      await db.execute(
        'CREATE TABLE taller_cache '
        '(id INTEGER PRIMARY KEY, json TEXT NOT NULL)',
      );
    }
  }

  Future<void> saveProfile(String json) async {
    final db = await database;
    if (db == null) return;
    await db.insert(
      'profile_cache',
      {'id': 1, 'json': json},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> loadProfile() async {
    final db = await database;
    if (db == null) return null;
    final rows = await db.query(
      'profile_cache',
      where: 'id = ?',
      whereArgs: const [1],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['json'] as String?;
  }

  Future<void> cacheVehicles(List<String> vehiclesJson) async {
    final db = await database;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete('vehicle_cache');
      for (var index = 0; index < vehiclesJson.length; index++) {
        await txn.insert('vehicle_cache', {
          'id': index + 1,
          'json': vehiclesJson[index],
        });
      }
    });
  }

  Future<List<String>> loadVehicles() async {
    final db = await database;
    if (db == null) return const [];
    final rows = await db.query('vehicle_cache', orderBy: 'id ASC');
    return rows.map((row) => row['json'] as String).toList();
  }

  Future<void> cacheTalleres(List<String> talleresJson) async {
    final db = await database;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete('taller_cache');
      for (var index = 0; index < talleresJson.length; index++) {
        await txn.insert('taller_cache', {
          'id': index + 1,
          'json': talleresJson[index],
        });
      }
    });
  }

  Future<List<String>> loadTalleres() async {
    final db = await database;
    if (db == null) return const [];
    final rows = await db.query('taller_cache', orderBy: 'id ASC');
    return rows.map((row) => row['json'] as String).toList();
  }

  Future<int> queueBitacora(String json, {int? regionId}) async {
    final db = await database;
    if (db == null) return -1;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.insert('pending_bitacora', {
      'json': json,
      'created_at': now,
      'pending_sync': 1,
      'synced': 0,
      'region_id': regionId,
      'attempt_count': 0,
      'updated_at': now,
    });
  }

  Future<List<String>> pendingBitacoras() async {
    final db = await database;
    if (db == null) return const [];
    final rows = await db.query(
      'pending_bitacora',
      orderBy: 'created_at ASC',
    );
    return rows.map((row) => row['json'] as String).toList();
  }

  Future<List<Map<String, dynamic>>> pendingSyncBitacoras() async {
    final db = await database;
    if (db == null) return const [];
    final rows = await db.query(
      'pending_bitacora',
      where: 'pending_sync = ? AND synced = ?',
      whereArgs: const [1, 0],
      orderBy: 'created_at ASC',
    );
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> markBitacoraSynced(int localId, int remoteId) async {
    final db = await database;
    if (db == null) return;
    await db.rawUpdate(
      'UPDATE pending_bitacora SET attempt_count = attempt_count + 1, '
      'synced = 1, pending_sync = 0, remote_id = ?, last_error = NULL, '
      'updated_at = ? WHERE id = ?',
      [
        remoteId,
        DateTime.now().toUtc().toIso8601String(),
        localId,
      ],
    );
  }

  Future<void> markBitacoraFailed(int localId, String error) async {
    final db = await database;
    if (db == null) return;
    await db.rawUpdate(
      'UPDATE pending_bitacora SET attempt_count = attempt_count + 1, '
      'last_error = ?, pending_sync = 1, synced = 0, '
      'updated_at = ? WHERE id = ?',
      [
        error,
        DateTime.now().toUtc().toIso8601String(),
        localId,
      ],
    );
  }

  Future<void> clearPendingBitacoras() async {
    final db = await database;
    if (db == null) return;
    await db.delete('pending_bitacora');
  }

  Future<void> clearCache() async {
    final db = await database;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete('profile_cache');
      await txn.delete('vehicle_cache');
      await txn.delete('taller_cache');
      await txn.delete('pending_bitacora');
    });
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
