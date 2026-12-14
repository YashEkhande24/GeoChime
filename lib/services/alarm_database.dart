import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/geo_alarm.dart';

class AlarmDatabase {
  AlarmDatabase._();

  static final AlarmDatabase instance = AlarmDatabase._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'geochime.db');
    _db = await openDatabase(
      fullPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE alarms (
            id TEXT PRIMARY KEY,
            label TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            radius_meters REAL NOT NULL,
            icon_type TEXT NOT NULL DEFAULT 'pin',
            trigger_mode TEXT NOT NULL,
            sound_type TEXT NOT NULL DEFAULT 'alarm',
            dismiss_challenge TEXT NOT NULL DEFAULT 'none',
            is_enabled INTEGER NOT NULL,
            pre_alert_enabled INTEGER NOT NULL,
            headphone_first INTEGER NOT NULL,
            override_silent INTEGER NOT NULL,
            repeat_daily INTEGER NOT NULL DEFAULT 0,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            auto_arm_bluetooth INTEGER NOT NULL DEFAULT 0,
            dwell_seconds INTEGER NOT NULL DEFAULT 0,
            next_alarm_id TEXT,
            active_start_minutes INTEGER,
            active_end_minutes INTEGER,
            created_at_ms INTEGER NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          const v2Cols = [
            "ALTER TABLE alarms ADD COLUMN note TEXT NOT NULL DEFAULT ''",
            "ALTER TABLE alarms ADD COLUMN icon_type TEXT NOT NULL DEFAULT 'pin'",
            "ALTER TABLE alarms ADD COLUMN sound_type TEXT NOT NULL DEFAULT 'alarm'",
            'ALTER TABLE alarms ADD COLUMN repeat_daily INTEGER NOT NULL DEFAULT 0',
            'ALTER TABLE alarms ADD COLUMN dwell_seconds INTEGER NOT NULL DEFAULT 0',
            'ALTER TABLE alarms ADD COLUMN active_start_minutes INTEGER',
            'ALTER TABLE alarms ADD COLUMN active_end_minutes INTEGER',
          ];
          for (final sql in v2Cols) {
            await db.execute(sql);
          }
        }
        if (oldVersion < 3) {
          const v3Cols = [
            "ALTER TABLE alarms ADD COLUMN dismiss_challenge TEXT NOT NULL DEFAULT 'none'",
            'ALTER TABLE alarms ADD COLUMN is_favorite INTEGER NOT NULL DEFAULT 0',
            'ALTER TABLE alarms ADD COLUMN auto_arm_bluetooth INTEGER NOT NULL DEFAULT 0',
            'ALTER TABLE alarms ADD COLUMN next_alarm_id TEXT',
          ];
          for (final sql in v3Cols) {
            await db.execute(sql);
          }
        }
      },
    );
    return _db!;
  }

  Future<List<GeoAlarm>> getAllAlarms() async {
    final db = await database;
    final rows = await db.query('alarms', orderBy: 'created_at_ms DESC');
    return rows.map(GeoAlarm.fromMap).toList();
  }

  Future<void> upsertAlarm(GeoAlarm alarm) async {
    final db = await database;
    await db.insert(
      'alarms',
      alarm.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAlarm(String id) async {
    final db = await database;
    await db.delete('alarms', where: 'id = ?', whereArgs: [id]);
  }
}
