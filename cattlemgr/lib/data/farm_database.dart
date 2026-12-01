import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/cattle.dart';
import 'cattle_csv.dart';

class FarmDatabase {
  FarmDatabase(this.database);

  final Database database;

  static Future<FarmDatabase> open() async {
    final directory = await getApplicationDocumentsDirectory();
    final database = await openDatabase(
      p.join(directory.path, 'cattle_manager.db'),
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
    );
    return FarmDatabase(database);
  }

  static Future<FarmDatabase> openForTesting() async {
    final database = await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
    );
    return FarmDatabase(database);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE cattle (
        id TEXT PRIMARY KEY,
        tag_number TEXT UNIQUE,
        name TEXT NOT NULL,
        gender TEXT NOT NULL DEFAULT 'F',
        breed TEXT NOT NULL DEFAULT 'Gir',
        life_stage TEXT NOT NULL DEFAULT 'Heifer',
        dob TEXT,
        approx_age_months INTEGER,
        birth_type TEXT,
        mother_tag TEXT,
        father_tag_or_bull TEXT,
        current_lactation_no INTEGER NOT NULL DEFAULT 0,
        last_lactation_date TEXT,
        dry_date TEXT,
        sale_priority TEXT NOT NULL DEFAULT 'Normal',
        sold_date TEXT,
        sold_notes TEXT,
        comments TEXT,
        latest_avg_liters REAL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX cattle_name_index ON cattle(name COLLATE NOCASE)',
    );
    await db.execute('''
      CREATE TABLE breeding_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id TEXT NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        ovulation_date TEXT,
        ai_date TEXT NOT NULL,
        bull_or_ai_code TEXT,
        pd_check_date TEXT,
        check_result TEXT NOT NULL DEFAULT 'Pending',
        expected_calving_date TEXT,
        actual_calving_date TEXT,
        calf_gender TEXT,
        calf_name TEXT,
        calf_tag TEXT,
        delivery_comments TEXT,
        UNIQUE(cattle_id, ai_date)
      )
    ''');
    await db.execute(
      'CREATE INDEX breeding_pd_date_index ON breeding_records(pd_check_date)',
    );
    await db.execute('''
      CREATE TABLE milking_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id TEXT NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        log_date TEXT NOT NULL,
        am_liters REAL NOT NULL DEFAULT 0,
        pm_liters REAL NOT NULL DEFAULT 0,
        total_liters REAL NOT NULL DEFAULT 0,
        remarks TEXT,
        UNIQUE(cattle_id, log_date)
      )
    ''');
    await db.execute('''
      CREATE TABLE medical_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cattle_id TEXT NOT NULL REFERENCES cattle(id) ON DELETE CASCADE,
        record_type TEXT NOT NULL,
        title TEXT NOT NULL,
        record_date TEXT NOT NULL,
        next_due_date TEXT,
        notes TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX medical_due_date_index ON medical_records(next_due_date)',
    );
    await db.execute(
      'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
  }

  Future<void> seedFirstRun() async {
    final seeded = await database.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['initial_herd_seeded'],
      limit: 1,
    );
    if (seeded.isNotEmpty) return;

    final csv = await rootBundle.loadString(
      'assets/data/cattle_manager_normalized_import.csv',
    );
    final records = CattleCsv.parse(csv);
    if (records.isEmpty) {
      throw StateError('The bundled cattle import file contains no records.');
    }
    await importRecords(records);
    await database.insert('app_settings', {
      'key': 'initial_herd_seeded',
      'value': 'true',
    });
  }

  Future<int> importRecords(List<Map<String, Object?>> records) async {
    var imported = 0;
    await database.transaction((txn) async {
      for (final record in records) {
        final id = record['id']! as String;
        final values = <String, Object?>{
          for (final key in const [
            'id',
            'tag_number',
            'name',
            'gender',
            'breed',
            'life_stage',
            'dob',
            'approx_age_months',
            'birth_type',
            'mother_tag',
            'father_tag_or_bull',
            'current_lactation_no',
            'last_lactation_date',
            'dry_date',
            'sale_priority',
            'sold_date',
            'sold_notes',
            'comments',
          ])
            key: record[key],
          'latest_avg_liters':
              record['latest_avg_liters'] ?? record['latest_total_avg_liters'],
          'updated_at': DateTime.now().toIso8601String(),
        };
        final current = await txn.query(
          'cattle',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (current.isEmpty) {
          values['created_at'] = DateTime.now().toIso8601String();
          await txn.insert('cattle', values);
        } else {
          values.remove('id');
          await txn.update('cattle', values, where: 'id = ?', whereArgs: [id]);
        }

        final aiDate = record['ai_date'] as String?;
        if (aiDate != null) {
          await txn.insert('breeding_records', {
            'cattle_id': id,
            'ai_date': aiDate,
            'bull_or_ai_code': record['bull_or_ai_code'],
            'pd_check_date': record['pd_check_date'],
            'check_result': record['check_result'] ?? 'Pending',
            'expected_calving_date': record['expected_calving_date'],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        imported++;
      }
    });
    return imported;
  }

  Future<List<Cattle>> getCattle() async {
    final rows = await database.rawQuery('''
      SELECT cattle.*,
        COALESCE((SELECT total_liters FROM milking_logs
         WHERE cattle_id = cattle.id ORDER BY log_date DESC LIMIT 1),
         cattle.latest_avg_liters)
         AS latest_milk_liters
      FROM cattle
      ORDER BY CASE WHEN tag_number IS NULL THEN 1 ELSE 0 END,
        CAST(tag_number AS INTEGER), name COLLATE NOCASE
    ''');
    return rows.map(Cattle.fromMap).toList();
  }

  Future<Cattle?> getCattleById(String id) async {
    final rows = await database.query(
      'cattle',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Cattle.fromMap(rows.first);
  }

  Future<void> saveCattle(Cattle cattle) async {
    final map = cattle.toMap();
    final existing = await database.query(
      'cattle',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [cattle.id],
      limit: 1,
    );
    if (existing.isEmpty) {
      map['created_at'] = DateTime.now().toIso8601String();
      await database.insert('cattle', map);
    } else {
      map.remove('id');
      await database.update(
        'cattle',
        map,
        where: 'id = ?',
        whereArgs: [cattle.id],
      );
    }
  }

  Future<List<Map<String, Object?>>> getBreedingRecords(String cattleId) =>
      database.query(
        'breeding_records',
        where: 'cattle_id = ?',
        whereArgs: [cattleId],
        orderBy: 'ai_date DESC',
      );

  Future<int> recordAi({
    required String cattleId,
    required String aiDate,
    required String bull,
    required String pdDate,
  }) async {
    return database.transaction((txn) async {
      final cattle = await txn.query(
        'cattle',
        columns: ['life_stage'],
        where: 'id = ?',
        whereArgs: [cattleId],
        limit: 1,
      );
      if (cattle.isEmpty) throw StateError('Animal no longer exists.');
      final duplicate = await txn.query(
        'breeding_records',
        columns: ['id'],
        where: 'cattle_id = ? AND ai_date = ?',
        whereArgs: [cattleId, aiDate],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw const FormatException(
          'An AI record already exists for this animal on this date.',
        );
      }
      final oldStage = cattle.first['life_stage']! as String;
      final newStage = oldStage.startsWith('Milking') ? 'Milking-AI' : 'Dry-AI';
      final id = await txn.insert('breeding_records', {
        'cattle_id': cattleId,
        'ai_date': aiDate,
        'bull_or_ai_code': bull,
        'pd_check_date': pdDate,
      });
      await txn.update(
        'cattle',
        {
          'life_stage': newStage,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [cattleId],
      );
      return id;
    });
  }

  Future<void> recordPdResult({
    required int recordId,
    required String result,
    required String? expectedCalvingDate,
  }) async {
    await database.transaction((txn) async {
      final records = await txn.query(
        'breeding_records',
        columns: ['cattle_id'],
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );
      if (records.isEmpty) {
        throw StateError('Breeding record no longer exists.');
      }
      final cattleId = records.first['cattle_id']! as String;
      final cattle = await txn.query(
        'cattle',
        columns: ['life_stage', 'current_lactation_no'],
        where: 'id = ?',
        whereArgs: [cattleId],
        limit: 1,
      );
      final oldStage = cattle.first['life_stage']! as String;
      final lactationNo =
          (cattle.first['current_lactation_no'] as num?)?.toInt() ?? 0;
      final isMilking = oldStage.startsWith('Milking');
      final stage = result == 'Pregnant'
          ? (isMilking ? 'Milking-Pregnant' : 'Dry-Pregnant')
          : (isMilking ? 'Milking' : (lactationNo == 0 ? 'Heifer' : 'Dry'));
      await txn.update(
        'breeding_records',
        {'check_result': result, 'expected_calving_date': expectedCalvingDate},
        where: 'id = ?',
        whereArgs: [recordId],
      );
      await txn.update(
        'cattle',
        {'life_stage': stage, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [cattleId],
      );
    });
  }

  Future<void> recordCalving({
    required int recordId,
    required String actualDate,
    required String? calfGender,
    required String? calfName,
    required String? calfTag,
    required String? comments,
  }) async {
    await database.transaction((txn) async {
      final records = await txn.query(
        'breeding_records',
        columns: ['cattle_id'],
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );
      if (records.isEmpty) {
        throw StateError('Breeding record no longer exists.');
      }
      final cattleId = records.first['cattle_id']! as String;
      await txn.update(
        'breeding_records',
        {
          'actual_calving_date': actualDate,
          'calf_gender': calfGender,
          'calf_name': calfName,
          'calf_tag': calfTag,
          'delivery_comments': comments,
        },
        where: 'id = ?',
        whereArgs: [recordId],
      );
      await txn.rawUpdate(
        '''
        UPDATE cattle
        SET current_lactation_no = current_lactation_no + 1,
            last_lactation_date = ?, life_stage = 'Milking', updated_at = ?
        WHERE id = ?
        ''',
        [actualDate, DateTime.now().toIso8601String(), cattleId],
      );
    });
  }

  Future<List<Map<String, Object?>>> getMilkingLogs(String cattleId) =>
      database.query(
        'milking_logs',
        where: 'cattle_id = ?',
        whereArgs: [cattleId],
        orderBy: 'log_date DESC',
        limit: 60,
      );

  Future<void> saveMilkingLogs({
    required String date,
    required Map<String, ({double am, double pm})> entries,
  }) async {
    await database.transaction((txn) async {
      for (final entry in entries.entries) {
        await txn.insert('milking_logs', {
          'cattle_id': entry.key,
          'log_date': date,
          'am_liters': entry.value.am,
          'pm_liters': entry.value.pm,
          'total_liters': entry.value.am + entry.value.pm,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Map<String, Object?>>> getMedicalRecords(String cattleId) =>
      database.query(
        'medical_records',
        where: 'cattle_id = ?',
        whereArgs: [cattleId],
        orderBy: 'record_date DESC',
      );

  Future<void> addMedicalRecord({
    required String cattleId,
    required String type,
    required String title,
    required String date,
    required String? nextDueDate,
    required String? notes,
  }) => addMedicalRecordsBatch(
    cattleIds: [cattleId],
    type: type,
    title: title,
    date: date,
    nextDueDate: nextDueDate,
    notes: notes,
  );

  Future<void> addMedicalRecordsBatch({
    required Iterable<String> cattleIds,
    required String type,
    required String title,
    required String date,
    required String? nextDueDate,
    required String? notes,
  }) async {
    await database.transaction((txn) async {
      for (final cattleId in cattleIds) {
        await txn.insert('medical_records', {
          'cattle_id': cattleId,
          'record_type': type,
          'title': title,
          'record_date': date,
          'next_due_date': nextDueDate,
          'notes': notes,
        });
      }
    });
  }

  Future<List<Map<String, Object?>>> getUpcomingAlerts(DateTime now) async {
    final through14 = _isoDate(now.add(const Duration(days: 14)));
    final through30 = _isoDate(now.add(const Duration(days: 30)));
    final through60 = _isoDate(now.add(const Duration(days: 60)));
    final breeding = await database.rawQuery(
      '''
      SELECT breeding_records.*, cattle.name, cattle.tag_number,
        'Pregnancy check' AS alert_type,
        breeding_records.pd_check_date AS sort_date
      FROM breeding_records JOIN cattle ON cattle.id = breeding_records.cattle_id
      WHERE cattle.life_stage NOT IN ('Sold', 'Deceased')
        AND breeding_records.check_result = 'Pending'
        AND breeding_records.pd_check_date IS NOT NULL
        AND breeding_records.pd_check_date <= ?
      UNION ALL
      SELECT breeding_records.*, cattle.name, cattle.tag_number,
        'Expected calving' AS alert_type,
        breeding_records.expected_calving_date AS sort_date
      FROM breeding_records JOIN cattle ON cattle.id = breeding_records.cattle_id
      WHERE cattle.life_stage NOT IN ('Sold', 'Deceased')
        AND breeding_records.check_result = 'Pregnant'
        AND breeding_records.actual_calving_date IS NULL
        AND breeding_records.expected_calving_date IS NOT NULL
        AND breeding_records.expected_calving_date <= ?
      UNION ALL
      SELECT breeding_records.*, cattle.name, cattle.tag_number,
        'Dry-off reminder' AS alert_type,
        breeding_records.expected_calving_date AS sort_date
      FROM breeding_records JOIN cattle ON cattle.id = breeding_records.cattle_id
      WHERE cattle.life_stage = 'Milking-Pregnant'
        AND breeding_records.check_result = 'Pregnant'
        AND breeding_records.actual_calving_date IS NULL
        AND breeding_records.expected_calving_date IS NOT NULL
        AND breeding_records.expected_calving_date > ?
        AND breeding_records.expected_calving_date <= ?
      ''',
      [through14, through30, through30, through60],
    );
    final medical = await database.rawQuery(
      '''
      SELECT medical_records.*, cattle.name, cattle.tag_number,
        'Medical due' AS alert_type,
        medical_records.next_due_date AS sort_date
      FROM medical_records JOIN cattle ON cattle.id = medical_records.cattle_id
      WHERE cattle.life_stage NOT IN ('Sold', 'Deceased')
        AND medical_records.next_due_date IS NOT NULL
        AND medical_records.next_due_date <= ?
      ''',
      [through30],
    );
    final combined = [...breeding, ...medical];
    combined.sort(
      (a, b) => ((a['sort_date'] as String?) ?? '').compareTo(
        (b['sort_date'] as String?) ?? '',
      ),
    );
    return combined;
  }

  Future<Map<String, List<Map<String, Object?>>>> exportTables() async {
    final results = <String, List<Map<String, Object?>>>{};
    for (final table in const [
      'cattle',
      'breeding_records',
      'milking_logs',
      'medical_records',
    ]) {
      results[table] = await database.query(table);
    }
    return results;
  }

  Future<void> restoreTables(Map<String, Object?> backup) async {
    final allowed = const [
      'cattle',
      'breeding_records',
      'milking_logs',
      'medical_records',
    ];
    await database.transaction((txn) async {
      for (final table in allowed.reversed) {
        await txn.delete(table);
      }
      for (final table in allowed) {
        final rows = backup[table];
        if (rows is! List) {
          throw const FormatException('Backup is missing a database table.');
        }
        for (final row in rows) {
          if (row is! Map) {
            throw const FormatException('Backup contains an invalid row.');
          }
          await txn.insert(
            table,
            Map<String, Object?>.from(row),
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
        }
      }
      await txn.insert('app_settings', {
        'key': 'initial_herd_seeded',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> loadSampleHerd() async {
    final samples = [
      const Cattle(
        id: 'SAMPLE-001',
        tagNumber: 'S-01',
        name: 'Gauri',
        breed: 'Gir',
        lifeStage: 'Milking',
        currentLactationNo: 2,
      ),
      const Cattle(
        id: 'SAMPLE-002',
        tagNumber: 'S-02',
        name: 'Kapila',
        breed: 'Suvarna Kapila',
        lifeStage: 'Heifer',
      ),
    ];
    await database.transaction((txn) async {
      for (final sample in samples) {
        final map = sample.toMap()
          ..['created_at'] = DateTime.now().toIso8601String();
        await txn.insert(
          'cattle',
          map,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.insert('app_settings', {
        'key': 'initial_herd_seeded',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> clearAllData() async {
    await database.transaction((txn) async {
      await txn.delete('medical_records');
      await txn.delete('milking_logs');
      await txn.delete('breeding_records');
      await txn.delete('cattle');
      await txn.insert('app_settings', {
        'key': 'initial_herd_seeded',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> close() => database.close();

  static String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
