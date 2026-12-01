import 'dart:io';

import 'package:cattlemgr/data/cattle_csv.dart';
import 'package:cattlemgr/data/farm_controller.dart';
import 'package:cattlemgr/data/farm_database.dart';
import 'package:cattlemgr/main.dart';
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

  test(
    'CSV import preserves latest milk liters and round-trips exported IDs',
    () async {
      final database = await FarmDatabase.openForTesting();
      addTearDown(database.close);

      await database.seedFirstRun();
      final parvati = (await database.getCattle()).firstWhere(
        (animal) => animal.id == 'TAG-53',
      );
      expect(parvati.latestMilkLiters, 4.2);

      final roundTrip = CattleCsv.parse(
        'id,tag_number,name,life_stage,latest_avg_liters\n'
        'UNTAGGED-CALF-123,,Ganga,F-Calf,1.5\n',
      );
      await database.importRecords(roundTrip);
      final ganga = await database.getCattleById('UNTAGGED-CALF-123');
      expect(ganga?.name, 'Ganga');
      expect(ganga?.latestMilkLiters, 1.5);
    },
  );

  test(
    'getUpcomingAlerts excludes sold cattle and orders alerts chronologically',
    () async {
      final database = await FarmDatabase.openForTesting();
      addTearDown(database.close);

      await database.saveCattle(
        const Cattle(
          id: 'SOLD-1',
          tagNumber: 'S-1',
          name: 'Sold Cow',
          lifeStage: 'Sold',
          salePriority: 'Sold',
        ),
      );
      await database.database.insert('breeding_records', {
        'cattle_id': 'SOLD-1',
        'ai_date': '2026-01-01',
        'bull_or_ai_code': 'Bull',
        'pd_check_date': '2026-03-07',
        'check_result': 'Pending',
      });

      await database.saveCattle(
        const Cattle(
          id: 'DRYOFF-1',
          tagNumber: 'D-1',
          name: 'DryOff Soon',
          lifeStage: 'Milking-Pregnant',
        ),
      );
      await database.database.insert('breeding_records', {
        'cattle_id': 'DRYOFF-1',
        'ai_date': '2025-07-01',
        'bull_or_ai_code': 'Bull',
        'pd_check_date': '2025-09-04',
        'check_result': 'Pregnant',
        'expected_calving_date': '2026-04-20',
      });

      await database.saveCattle(
        const Cattle(
          id: 'CALVE-1',
          tagNumber: 'C-1',
          name: 'Calving Soon',
          lifeStage: 'Milking-Pregnant',
        ),
      );
      await database.database.insert('breeding_records', {
        'cattle_id': 'CALVE-1',
        'ai_date': '2025-06-10',
        'bull_or_ai_code': 'Bull',
        'pd_check_date': '2025-08-14',
        'check_result': 'Pregnant',
        'expected_calving_date': '2026-03-25',
      });

      final alerts = await database.getUpcomingAlerts(DateTime(2026, 3, 1));
      expect(alerts.where((a) => a['cattle_id'] == 'SOLD-1'), isEmpty);
      expect(
        alerts.where((a) => a['cattle_id'] == 'CALVE-1').single['alert_type'],
        'Expected calving',
      );
      expect(
        alerts.where((a) => a['cattle_id'] == 'DRYOFF-1').single['alert_type'],
        'Dry-off reminder',
      );
      expect(alerts.map((a) => a['cattle_id']).toList(), [
        'CALVE-1',
        'DRYOFF-1',
      ]);
    },
  );

  test('heifer AI uses Dry-AI and reverts to Heifer on repeat PD', () async {
    final database = await FarmDatabase.openForTesting();
    addTearDown(database.close);
    await database.saveCattle(
      const Cattle(
        id: 'HEIFER-1',
        tagNumber: 'H-1',
        name: 'Gori',
        lifeStage: 'Heifer',
        currentLactationNo: 0,
      ),
    );
    final controller = FarmController(database);
    final aiDate = DateTime(2026, 2, 1);

    await controller.logAi(
      cattleId: 'HEIFER-1',
      aiDate: aiDate,
      bull: 'Madhav',
    );
    expect((await database.getCattleById('HEIFER-1'))?.lifeStage, 'Dry-AI');

    await expectLater(
      () => controller.logAi(
        cattleId: 'HEIFER-1',
        aiDate: aiDate,
        bull: 'Madhav',
      ),
      throwsFormatException,
    );

    final recordId =
        (await database.getBreedingRecords('HEIFER-1')).single['id']! as int;
    await controller.logPdResult(recordId, 'Not Pregnant / Repeat', aiDate);
    expect((await database.getCattleById('HEIFER-1'))?.lifeStage, 'Heifer');
  });

  testWidgets(
    'tapping a cow opens AnimalProfileScreen and EditAnimalScreen without provider errors',
    (tester) async {
      final controller = await tester.runAsync(() async {
        final database = await FarmDatabase.openForTesting();
        addTearDown(() => database.close());
        await database.saveCattle(
          const Cattle(
            id: 'TAG-53',
            tagNumber: '53',
            name: 'Parvati',
            breed: 'Gir',
            lifeStage: 'Milking-AI',
            currentLactationNo: 4,
            latestMilkLiters: 4.2,
          ),
        );
        final ctrl = FarmController(database);
        await ctrl.refresh();
        return ctrl;
      });

      await tester.pumpWidget(CattleManagerApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Herd'));
      await tester.pumpAndSettle();

      expect(find.text('Parvati'), findsOneWidget);
      await tester.tap(find.text('Parvati'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Breeding timeline'), findsOneWidget);
      expect(find.text('Parvati'), findsWidgets);

      await tester.tap(find.byTooltip('Edit animal'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Edit animal'), findsOneWidget);
    },
  );
}
