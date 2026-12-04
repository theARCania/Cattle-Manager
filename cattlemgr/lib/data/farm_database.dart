import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show databaseFactoryFfi, sqfliteFfiInit;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import 'cattle_csv.dart';

/// Days from AI to pregnancy check, and from AI to calving (from the sheet).
const checkDays = 75;
const dueDays = 285;

const herdAsset = 'assets/data/herd.csv';

class FarmDatabase {
  FarmDatabase(this.db);

  final Database db;

  static const _tables = ['cattle', 'breeding', 'daily_milk', 'weekly_milk', 'health'];

  static Future<FarmDatabase> open() async {
    // Windows/Linux have no native sqflite; use the bundled SQLite via FFI and
    // keep the file in AppData rather than the user's Documents folder.
    final desktop = Platform.isWindows || Platform.isLinux;
    if (desktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = desktop
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    return FarmDatabase(
      await openDatabase(
        p.join(dir.path, 'cattle_v2.db'),
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
      ),
    );
  }

  static Future<FarmDatabase> openForTesting() async => FarmDatabase(
    await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      singleInstance: false,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _create,
    ),
  );

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE cattle (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL DEFAULT '',
        tag TEXT,
        stage TEXT NOT NULL,
        dob TEXT,
        mother TEXT,
        father TEXT,
        lact_no INTEGER,
        lact_date TEXT,
        ai_date TEXT,
        check_date TEXT,
        due_date TEXT,
        bull TEXT,
        comments TEXT,
        sold_date TEXT,
        sold_note TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE breeding (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id INTEGER NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        ai_date TEXT NOT NULL,
        bull TEXT,
        check_date TEXT,
        result TEXT NOT NULL DEFAULT 'Pending',
        due_date TEXT,
        calving_date TEXT
      )''');
    await db.execute('''
      CREATE TABLE daily_milk (
        date TEXT PRIMARY KEY,
        morning REAL NOT NULL DEFAULT 0,
        evening REAL NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE weekly_milk (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id INTEGER NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        date TEXT NOT NULL,
        morning REAL NOT NULL DEFAULT 0,
        evening REAL NOT NULL DEFAULT 0,
        UNIQUE(cattle_id, date)
      )''');
    await db.execute('''
      CREATE TABLE health (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id INTEGER NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        type TEXT NOT NULL,
        date TEXT NOT NULL,
        next_due TEXT,
        notes TEXT
      )''');
    await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');
  }

  // ---------------------------------------------------------------- seeding

  Future<void> seedFirstRun({String? csvOverride}) async {
    final done = await db.query('settings', where: "key = 'seeded'");
    if (done.isNotEmpty) return;
    final text = csvOverride ?? await rootBundle.loadString(herdAsset);
    await importSheet(CattleCsv.parse(text));
    await db.insert('settings', {'key': 'seeded', 'value': '1'});
  }

  Future<void> importSheet(List<SheetRow> rows) async {
    await db.transaction((txn) async {
      for (final row in rows) {
        final c = row.cattle;
        final id = await txn.insert('cattle', c.toMap());
        if (c.aiDate != null) {
          await txn.insert('breeding', {
            'cattle_id': id,
            'ai_date': c.aiDate,
            'bull': c.bull,
            'check_date': c.checkDate,
            'result': pregnantStages.contains(c.stage) || c.dueDate != null
                ? 'Pregnant'
                : 'Pending',
            'due_date': c.dueDate,
          });
        }
        if (row.vax != null || row.vaxDate != null) {
          await txn.insert('health', {
            'cattle_id': id,
            'type': 'Vaccination',
            'date': row.vaxDate ?? isoDate(today()),
            'notes': row.vax,
          });
        }
      }
    });
  }

  // ----------------------------------------------------------------- cattle

  Future<List<Cattle>> allCattle() async =>
      (await db.query('cattle', orderBy: 'sort_order, id')).map(Cattle.fromMap).toList();

  Future<Cattle?> cattleById(int id) async {
    final rows = await db.query('cattle', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Cattle.fromMap(rows.first);
  }

  Future<int> saveCattle(Cattle c) async {
    if (c.id == null) {
      final map = c.toMap();
      final max = await db.rawQuery('SELECT MAX(sort_order) AS m FROM cattle');
      map['sort_order'] = ((max.first['m'] as num?)?.toInt() ?? 0) + 1;
      return db.insert('cattle', map);
    }
    await db.update('cattle', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  Future<void> deleteCattle(int id) =>
      db.delete('cattle', where: 'id = ?', whereArgs: [id]);

  Future<void> setStage(int id, String stage) =>
      db.update('cattle', {'stage': stage}, where: 'id = ?', whereArgs: [id]);

  Future<void> sell(int id, String date, String? note) => db.update(
    'cattle',
    {'sold_date': date, 'sold_note': (note?.trim().isEmpty ?? true) ? null : note!.trim()},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> undoSale(int id) => db.update(
    'cattle',
    {'sold_date': null, 'sold_note': null},
    where: 'id = ?',
    whereArgs: [id],
  );

  // --------------------------------------------------------------- breeding

  Future<void> logAi(int id, String aiDate, String bullName) async {
    await db.transaction((txn) async {
      final c = Cattle.fromMap((await txn.query('cattle', where: 'id = ?', whereArgs: [id])).first);
      final check = addDays(aiDate, checkDays);
      await txn.update(
        'cattle',
        {
          'stage': c.isMilking ? milkAi : dryAi,
          'ai_date': aiDate,
          'check_date': check,
          'due_date': null,
          'bull': bullName.trim(),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('breeding', {
        'cattle_id': id,
        'ai_date': aiDate,
        'bull': bullName.trim(),
        'check_date': check,
      });
    });
  }

  Future<void> checkResult(int id, {required bool pregnant}) async {
    await db.transaction((txn) async {
      final c = Cattle.fromMap((await txn.query('cattle', where: 'id = ?', whereArgs: [id])).first);
      final String stage;
      String? due;
      if (pregnant) {
        stage = c.isMilking ? milkPr : dryPr;
        due = c.aiDate == null ? null : addDays(c.aiDate!, dueDays);
      } else if (c.isMilking) {
        stage = milking;
      } else {
        final neverCalved = (c.lactNo ?? 0) == 0 && c.lactDate == null;
        stage = neverCalved ? heifer : dry;
      }
      await txn.update(
        'cattle',
        pregnant
            ? {'stage': stage, 'due_date': due}
            : {'stage': stage, 'ai_date': null, 'check_date': null, 'due_date': null, 'bull': null},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (c.aiDate != null) {
        await txn.update(
          'breeding',
          {'result': pregnant ? 'Pregnant' : 'Empty', 'due_date': due},
          where: 'cattle_id = ? AND ai_date = ?',
          whereArgs: [id, c.aiDate],
        );
      }
    });
  }

  /// Cow calved: Lact. +1, back to Milking, and the calf is added to the herd.
  /// [calfStage] is F-Calf, M-Calf, or null when there is no live calf.
  Future<int?> calved(int id, String date, {String? calfStage, String? calfName, String? calfTag}) async {
    return db.transaction((txn) async {
      final c = Cattle.fromMap((await txn.query('cattle', where: 'id = ?', whereArgs: [id])).first);
      await txn.update(
        'cattle',
        {
          'stage': milking,
          'lact_no': (c.lactNo ?? 0) + 1,
          'lact_date': date,
          'ai_date': null,
          'check_date': null,
          'due_date': null,
          'bull': null,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (c.aiDate != null) {
        await txn.update(
          'breeding',
          {'calving_date': date, 'result': 'Pregnant'},
          where: 'cattle_id = ? AND ai_date = ?',
          whereArgs: [id, c.aiDate],
        );
      }
      if (calfStage == null) return null;
      final max = await txn.rawQuery('SELECT MAX(sort_order) AS m FROM cattle');
      return txn.insert(
        'cattle',
        Cattle(
          name: calfName?.trim() ?? '',
          tag: calfTag,
          stage: calfStage,
          dob: date,
          mother: c.name.trim().isEmpty ? c.tag : c.name,
          father: c.bull,
          sortOrder: ((max.first['m'] as num?)?.toInt() ?? 0) + 1,
        ).toMap(),
      );
    });
  }

  Future<List<Map<String, Object?>>> breedingHistory(int id) =>
      db.query('breeding', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'ai_date DESC');

  // ------------------------------------------------------------------- milk

  Future<void> saveDailyMilk(String date, double morning, double evening) => db.insert(
    'daily_milk',
    {'date': date, 'morning': morning, 'evening': evening},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<List<Map<String, Object?>>> dailyMilk({int limit = 30}) =>
      db.query('daily_milk', orderBy: 'date DESC', limit: limit);

  Future<void> saveWeeklyMilk(String date, Map<int, ({double morning, double evening})> entries) async {
    await db.transaction((txn) async {
      for (final e in entries.entries) {
        await txn.insert(
          'weekly_milk',
          {'cattle_id': e.key, 'date': date, 'morning': e.value.morning, 'evening': e.value.evening},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<Map<String, Object?>>> weeklyMilkForDate(String date) =>
      db.query('weekly_milk', where: 'date = ?', whereArgs: [date]);

  Future<List<Map<String, Object?>>> weeklyMilkForCow(int id) =>
      db.query('weekly_milk', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'date DESC', limit: 12);

  // ----------------------------------------------------------------- health

  Future<void> addHealth(int id, String type, String date, String? nextDue, String? notes) =>
      db.insert('health', {
        'cattle_id': id,
        'type': type,
        'date': date,
        'next_due': nextDue,
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
      });

  Future<void> deleteHealth(int recordId) =>
      db.delete('health', where: 'id = ?', whereArgs: [recordId]);

  Future<List<Map<String, Object?>>> healthForCow(int id) =>
      db.query('health', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'date DESC');

  /// Latest next-due date per cow and type, for the home reminders.
  Future<List<Map<String, Object?>>> healthDue(String through) => db.rawQuery(
    '''
    SELECT h.*, c.name, c.tag FROM health h JOIN cattle c ON c.id = h.cattle_id
    WHERE c.sold_date IS NULL AND h.next_due IS NOT NULL AND h.next_due <= ?
      AND NOT EXISTS (SELECT 1 FROM health h2 WHERE h2.cattle_id = h.cattle_id
        AND h2.type = h.type AND h2.date > h.date)
    ORDER BY h.next_due''',
    [through],
  );

  // ----------------------------------------------------------------- backup

  Future<Map<String, Object?>> exportAll() async => {
    for (final t in _tables) t: await db.query(t),
  };

  Future<void> restoreAll(Map<String, Object?> data) async {
    for (final t in _tables) {
      if (data[t] is! List) throw FormatException('Backup is missing "$t".');
    }
    await db.transaction((txn) async {
      for (final t in _tables.reversed) {
        await txn.delete(t);
      }
      for (final t in _tables) {
        for (final row in data[t]! as List) {
          await txn.insert(t, Map<String, Object?>.from(row as Map));
        }
      }
      await txn.insert('settings', {'key': 'seeded', 'value': '1'},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> close() => db.close();
}
