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

/// Days after AI to watch whether the cow comes back in heat (AI failed).
const heatDays = 20;

/// Default "next due" gaps for health records; changeable in More → Settings.
const defaultDewormDays = 60;
const defaultVaccineDays = 365;

/// Values of `breeding.heat`.
const noHeat = 'No heat';
const cameInHeatValue = 'Heat';

const herdAsset = 'assets/data/herd.csv';

class FarmDatabase {
  FarmDatabase(this.db, {this.dataDir});

  final Database db;

  /// Folder holding the database; cow photos live in its `photos` folder.
  /// Null in tests that never touch photos.
  final String? dataDir;

  static const _tables = ['cattle', 'breeding', 'lactation', 'daily_milk', 'weekly_milk', 'health', 'cash'];

  /// Tables an older backup may not have yet.
  static const _optionalTables = {'lactation', 'cash'};

  static const _version = 4;

  static Future<FarmDatabase> open() async {
    // Windows/Linux have no native sqflite; use the bundled SQLite via FFI and
    // keep the file in AppData rather than the user's Documents folder.
    final desktop = Platform.isWindows || Platform.isLinux;
    if (desktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    // On Windows the support folder is named after the product, so renaming the
    // app would start an empty database; keep the original "Cattle Manager" folder.
    final dir = desktop
        ? Directory(p.join(p.dirname((await getApplicationSupportDirectory()).path), 'Cattle Manager'))
        : await getApplicationDocumentsDirectory();
    await dir.create(recursive: true);
    return openAt(p.join(dir.path, 'cattle_v2.db'));
  }

  static Future<FarmDatabase> openAt(String path) async => FarmDatabase(
    dataDir: p.dirname(path),
    await openDatabase(
      path,
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _create,
      onUpgrade: _upgrade,
    ),
  );

  static Future<FarmDatabase> openForTesting({String? dataDir}) async => FarmDatabase(
    dataDir: dataDir,
    await openDatabase(
      inMemoryDatabasePath,
      version: _version,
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
        deceased_date TEXT,
        deceased_note TEXT,
        ward TEXT,
        photo TEXT,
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
        calving_date TEXT,
        heat TEXT
      )''');
    await _createLactation(db);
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
        estimated INTEGER NOT NULL DEFAULT 0,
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
    await _createCash(db);
  }

  /// Cash book, like the farm's Cash sheet: each line is money received or paid.
  static Future<void> _createCash(DatabaseExecutor db) => db.execute('''
    CREATE TABLE cash (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      received REAL NOT NULL DEFAULT 0,
      paid REAL NOT NULL DEFAULT 0,
      particulars TEXT NOT NULL DEFAULT '',
      party TEXT NOT NULL DEFAULT ''
    )''');

  static Future<void> _createLactation(DatabaseExecutor db) => db.execute('''
    CREATE TABLE lactation (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      cattle_id INTEGER NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
      lact_no INTEGER NOT NULL,
      calving_date TEXT NOT NULL,
      bull TEXT,
      calf_id INTEGER,
      ai_attempts INTEGER,
      UNIQUE(cattle_id, lact_no)
    )''');

  /// Phones already running version 1 keep their data and gain the new columns.
  static Future<void> _upgrade(Database db, int from, int to) async {
    if (from < 2) {
      await db.execute('ALTER TABLE cattle ADD COLUMN ward TEXT');
      await db.execute('ALTER TABLE breeding ADD COLUMN heat TEXT');
      await _createLactation(db);
      await _backfillLactations(db);
      await db.execute("UPDATE breeding SET heat = ? WHERE result != 'Pending' OR ai_date < ?", [
        noHeat,
        addDays(isoDate(today()), -heatDays),
      ]);
    }
    if (from < 3) {
      await db.execute('ALTER TABLE cattle ADD COLUMN photo TEXT');
      await _createCash(db);
    }
    if (from < 4) {
      await db.execute('ALTER TABLE cattle ADD COLUMN deceased_date TEXT');
      await db.execute('ALTER TABLE cattle ADD COLUMN deceased_note TEXT');
      await db.execute('ALTER TABLE weekly_milk ADD COLUMN estimated INTEGER NOT NULL DEFAULT 0');
      // A cash table made by version 3 lacks the party column.
      final cols = await db.rawQuery('PRAGMA table_info(cash)');
      if (!cols.any((c) => c['name'] == 'party')) {
        await db.execute("ALTER TABLE cash ADD COLUMN party TEXT NOT NULL DEFAULT ''");
      }
    }
  }

  /// One lactation row for each cow's current Lact./Lact. Date from the sheet.
  static Future<void> _backfillLactations(DatabaseExecutor db) => db.execute('''
    INSERT OR IGNORE INTO lactation (cattle_id, lact_no, calving_date)
    SELECT id, lact_no, lact_date FROM cattle
    WHERE lact_no IS NOT NULL AND lact_no > 0 AND lact_date IS NOT NULL''');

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
          final pregnant = pregnantStages.contains(c.stage) || c.dueDate != null;
          final heatPassed = addDays(c.aiDate!, heatDays).compareTo(isoDate(today())) < 0;
          await txn.insert('breeding', {
            'cattle_id': id,
            'ai_date': c.aiDate,
            'bull': c.bull,
            'check_date': c.checkDate,
            'result': pregnant ? 'Pregnant' : 'Pending',
            'due_date': c.dueDate,
            // Sheet AIs already past day 20 didn't repeat, so no heat check is owed.
            'heat': pregnant || heatPassed ? noHeat : null,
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
      await _backfillLactations(txn);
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
    return db.transaction((txn) async {
      final int id;
      if (c.id == null) {
        final map = c.toMap();
        final max = await txn.rawQuery('SELECT MAX(sort_order) AS m FROM cattle');
        map['sort_order'] = ((max.first['m'] as num?)?.toInt() ?? 0) + 1;
        id = await txn.insert('cattle', map);
      } else {
        await txn.update('cattle', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
        id = c.id!;
      }
      // Keep the lactation record in step with a hand-edited Lact./Lact. Date.
      if ((c.lactNo ?? 0) > 0 && c.lactDate != null) {
        final changed = await txn.update(
          'lactation',
          {'calving_date': c.lactDate},
          where: 'cattle_id = ? AND lact_no = ?',
          whereArgs: [id, c.lactNo],
        );
        if (changed == 0) {
          await txn.insert('lactation', {'cattle_id': id, 'lact_no': c.lactNo, 'calving_date': c.lactDate});
        }
      }
      return id;
    });
  }

  Future<void> setWard(int id, String? ward) => db.update('cattle', {'ward': ward}, where: 'id = ?', whereArgs: [id]);

  Future<void> deleteCattle(int id) => db.delete('cattle', where: 'id = ?', whereArgs: [id]);

  Future<void> setStage(int id, String stage) =>
      db.update('cattle', {'stage': stage}, where: 'id = ?', whereArgs: [id]);

  Future<void> sell(int id, String date, String? note) => db.update(
    'cattle',
    {'sold_date': date, 'sold_note': (note?.trim().isEmpty ?? true) ? null : note!.trim(), 'ward': null},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> undoSale(int id) =>
      db.update('cattle', {'sold_date': null, 'sold_note': null}, where: 'id = ?', whereArgs: [id]);

  /// Died: leaves the herd and counts but stays in its mother's offspring.
  Future<void> markDeceased(int id, String date, String? note) => db.update(
    'cattle',
    {'deceased_date': date, 'deceased_note': (note?.trim().isEmpty ?? true) ? null : note!.trim(), 'ward': null},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> undoDeceased(int id) =>
      db.update('cattle', {'deceased_date': null, 'deceased_note': null}, where: 'id = ?', whereArgs: [id]);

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
      // An AI still pending when a new one is done did not take.
      await txn.update(
        'breeding',
        {'result': 'Repeat'},
        where: "cattle_id = ? AND result = 'Pending'",
        whereArgs: [id],
      );
      await txn.insert('breeding', {'cattle_id': id, 'ai_date': aiDate, 'bull': bullName.trim(), 'check_date': check});
    });
  }

  /// Day-20 heat check. Back in heat means the AI failed: the cow goes back to
  /// open (Milking / Dry / Heifer) so the next AI can be logged.
  Future<void> heatResult(int id, {required bool cameInHeat}) async {
    await db.transaction((txn) async {
      final c = Cattle.fromMap((await txn.query('cattle', where: 'id = ?', whereArgs: [id])).first);
      if (c.aiDate != null) {
        await txn.update(
          'breeding',
          cameInHeat ? {'heat': cameInHeatValue, 'result': 'Repeat'} : {'heat': noHeat},
          where: _latestAiForDate,
          whereArgs: [id, c.aiDate],
        );
      }
      if (cameInHeat) {
        await txn.update(
          'cattle',
          {'stage': _openStage(c), 'ai_date': null, 'check_date': null, 'due_date': null, 'bull': null},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  /// The most recent AI record with the cow's current AI date. Two AIs can
  /// share a date, so never update every row with that date.
  static const _latestAiForDate = 'id = (SELECT MAX(id) FROM breeding WHERE cattle_id = ? AND ai_date = ?)';

  static String _openStage(Cattle c) {
    if (c.isMilking) return milking;
    final neverCalved = (c.lactNo ?? 0) == 0 && c.lactDate == null;
    return neverCalved ? heifer : dry;
  }

  Future<void> checkResult(int id, {required bool pregnant}) async {
    await db.transaction((txn) async {
      final c = Cattle.fromMap((await txn.query('cattle', where: 'id = ?', whereArgs: [id])).first);
      final String stage;
      String? due;
      if (pregnant) {
        stage = c.isMilking ? milkPr : dryPr;
        due = c.aiDate == null ? null : addDays(c.aiDate!, dueDays);
      } else {
        stage = _openStage(c);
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
          where: _latestAiForDate,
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
          where: _latestAiForDate,
          whereArgs: [id, c.aiDate],
        );
      }
      final attempts = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM breeding WHERE cattle_id = ? AND ai_date <= ? AND ai_date > ?', [
          id,
          date,
          c.lactDate ?? '',
        ]),
      );
      int? calfId;
      if (calfStage != null) {
        final max = await txn.rawQuery('SELECT MAX(sort_order) AS m FROM cattle');
        calfId = await txn.insert(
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
      }
      await txn.insert('lactation', {
        'cattle_id': id,
        'lact_no': (c.lactNo ?? 0) + 1,
        'calving_date': date,
        'bull': c.bull,
        'calf_id': calfId,
        'ai_attempts': (attempts ?? 0) == 0 ? null : attempts,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return calfId;
    });
  }

  /// Bull of the cow's latest AI, to prefill the next one.
  Future<String?> lastBull(int id) async {
    final rows = await db.query(
      'breeding',
      columns: ['bull'],
      where: 'cattle_id = ? AND bull IS NOT NULL',
      whereArgs: [id],
      orderBy: 'ai_date DESC, id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['bull'] as String?;
  }

  Future<List<Map<String, Object?>>> lactations(int id) =>
      db.query('lactation', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'lact_no DESC');

  /// AIs that still need their day-20 heat check.
  Future<List<Map<String, Object?>>> pendingHeatChecks() => db.rawQuery('''
    SELECT b.ai_date, c.id AS cattle_id, c.name, c.tag FROM breeding b
    JOIN cattle c ON c.id = b.cattle_id AND c.ai_date = b.ai_date
    WHERE c.sold_date IS NULL AND b.heat IS NULL AND b.result = 'Pending'
    ORDER BY b.ai_date''');

  Future<List<Map<String, Object?>>> breedingHistory(int id) =>
      db.query('breeding', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'ai_date DESC, id DESC');

  // ------------------------------------------------------------------- milk

  Future<void> saveDailyMilk(String date, double morning, double evening) => db.insert('daily_milk', {
    'date': date,
    'morning': morning,
    'evening': evening,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Map<String, Object?>>> dailyMilk({int limit = 30}) =>
      db.query('daily_milk', orderBy: 'date DESC', limit: limit);

  /// Daily herd totals from [from] to [to], both inclusive.
  Future<List<Map<String, Object?>>> dailyMilkBetween(String from, String to) =>
      db.query('daily_milk', where: 'date >= ? AND date <= ?', whereArgs: [from, to], orderBy: 'date');

  Future<void> saveWeeklyMilk(
    String date,
    Map<int, ({double morning, double evening})> entries, {
    Set<int> estimated = const {},
  }) async {
    await db.transaction((txn) async {
      for (final e in entries.entries) {
        await txn.insert('weekly_milk', {
          'cattle_id': e.key,
          'date': date,
          'morning': e.value.morning,
          'evening': e.value.evening,
          'estimated': estimated.contains(e.key) ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Map<String, Object?>>> weeklyMilkForDate(String date) =>
      db.query('weekly_milk', where: 'date = ?', whereArgs: [date]);

  /// Every cow's Sunday entries before [date], newest first.
  Future<List<Map<String, Object?>>> weeklyMilkBefore(String date) =>
      db.query('weekly_milk', where: 'date < ?', whereArgs: [date], orderBy: 'date DESC');

  Future<List<Map<String, Object?>>> weeklyMilkForCow(int id, {int? limit = 12}) =>
      db.query('weekly_milk', where: 'cattle_id = ?', whereArgs: [id], orderBy: 'date DESC', limit: limit);

  // ----------------------------------------------------------------- health

  Future<void> addHealth(int id, String type, String date, String? nextDue, String? notes) => db.insert('health', {
    'cattle_id': id,
    'type': type,
    'date': date,
    'next_due': nextDue,
    'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
  });

  /// The same vaccination/deworming for many animals at once.
  Future<void> addHealthMany(Iterable<int> ids, String type, String date, String? nextDue, String? notes) =>
      db.transaction((txn) async {
        for (final id in ids) {
          await txn.insert('health', {
            'cattle_id': id,
            'type': type,
            'date': date,
            'next_due': nextDue,
            'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
          });
        }
      });

  Future<void> deleteHealth(int recordId) => db.delete('health', where: 'id = ?', whereArgs: [recordId]);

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

  // --------------------------------------------------------------- settings

  Future<int?> intSetting(String key) async {
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : int.tryParse('${rows.first['value']}');
  }

  Future<void> setIntSetting(String key, int value) =>
      db.insert('settings', {'key': key, 'value': '$value'}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> setPhoto(int id, String? fileName) =>
      db.update('cattle', {'photo': fileName}, where: 'id = ?', whereArgs: [id]);

  // ------------------------------------------------------------------- cash

  Future<List<Map<String, Object?>>> cashEntries() => db.query('cash', orderBy: 'date DESC, id DESC');

  Future<int> saveCash({
    int? id,
    required String date,
    required double received,
    required double paid,
    required String particulars,
    String party = '',
  }) async {
    final row = {
      'date': date,
      'received': received,
      'paid': paid,
      'particulars': particulars.trim(),
      'party': party.trim(),
    };
    if (id == null) return db.insert('cash', row);
    await db.update('cash', row, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> deleteCash(int id) => db.delete('cash', where: 'id = ?', whereArgs: [id]);

  Future<void> importCash(List<Map<String, Object?>> rows) => db.transaction((txn) async {
    for (final r in rows) {
      await txn.insert('cash', r);
    }
  });

  // ----------------------------------------------------------------- backup

  Future<Map<String, Object?>> exportAll() async => {for (final t in _tables) t: await db.query(t)};

  Future<void> restoreAll(Map<String, Object?> data) async {
    for (final t in _tables) {
      if (data[t] is! List && !_optionalTables.contains(t)) {
        throw FormatException('Backup is missing "$t".');
      }
    }
    await db.transaction((txn) async {
      for (final t in _tables.reversed) {
        await txn.delete(t);
      }
      for (final t in _tables) {
        for (final row in (data[t] as List?) ?? const []) {
          await txn.insert(t, Map<String, Object?>.from(row as Map));
        }
      }
      if (data['lactation'] == null) await _backfillLactations(txn);
      await txn.insert('settings', {'key': 'seeded', 'value': '1'}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> close() => db.close();
}
