import 'dart:io';

import 'package:cattlemgr/data/cattle_csv.dart';
import 'package:cattlemgr/data/farm_controller.dart';
import 'package:cattlemgr/data/farm_database.dart';
import 'package:cattlemgr/models/cattle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  test('bundled normalized CSV parses all 65 animals and untagged calves', () {
    final csv = File('assets/data/cattle_manager_normalized_import.csv')
        .readAsStringSync();
    final records = CattleCsv.parse(csv);

    expect(records.length, 65);
    expect(records.where((row) => row['tag_number'] == null), isNotEmpty);
    expect(records.first['dob'], isNull);
    expect(records.firstWhere((row) => row['name'] == 'Kinjal')['id'], 'TAG-2');
  });

  test('CSV parser accepts Indian dates and rejects malformed dates', () {
    final records = CattleCsv.parse(
      'tag_number,name,dob\n8,Kaveri,04/11/2024\n',
    );
    expect(records.single['dob'], '2024-11-04');
    expect(
      () => CattleCsv.parse('tag_number,name,dob\n8,Kaveri,31/02/2024\n'),
      throwsFormatException,
    );
  });

  test(
    'first-run seeding imports source cattle and does not reseed after clear',
    () async {
      final database = await FarmDatabase.openForTesting();
      addTearDown(database.close);

      await database.seedFirstRun();
      expect(await database.getCattle(), hasLength(65));
      expect(await database.getBreedingRecords('TAG-53'), hasLength(1));

      await database.seedFirstRun();
      expect(await database.getCattle(), hasLength(65));

      await database.clearAllData();
      await database.seedFirstRun();
      expect(await database.getCattle(), isEmpty);
    },
  );

  test(
    'AI, pregnancy diagnosis and calving update cattle stage and lactation',
    () async {
      final database = await FarmDatabase.openForTesting();
      addTearDown(database.close);
      final animal = const Cattle(
        id: 'TEST-1',
        tagNumber: 'T-1',
        name: 'Test cow',
        lifeStage: 'Milking',
        currentLactationNo: 2,
      );
      await database.saveCattle(animal);
      final controller = FarmController(database);
      final aiDate = DateTime(2026, 1, 10);

      await controller.logAi(
        cattleId: animal.id,
        aiDate: aiDate,
        bull: 'Keshav.1',
      );
      expect(
        (await database.getCattleById(animal.id))?.lifeStage,
        'Milking-AI',
      );
      final records = await database.getBreedingRecords(animal.id);
      expect(records.single['pd_check_date'], '2026-03-16');

      await controller.logPdResult(
        records.single['id']! as int,
        'Pregnant',
        aiDate,
      );
      expect(
        (await database.getCattleById(animal.id))?.lifeStage,
        'Milking-Pregnant',
      );
      final pregnant = (await database.getBreedingRecords(animal.id)).single;
      expect(pregnant['expected_calving_date'], '2026-10-20');

      await database.recordCalving(
        recordId: pregnant['id']! as int,
        actualDate: '2026-10-20',
        calfGender: 'F',
        calfName: 'New calf',
        calfTag: null,
        comments: null,
      );
      final afterCalving = await database.getCattleById(animal.id);
      expect(afterCalving?.lifeStage, 'Milking');
      expect(afterCalving?.currentLactationNo, 3);
      expect(afterCalving?.lastLactationDate, '2026-10-20');
    },
  );
}
