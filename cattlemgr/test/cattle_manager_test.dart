import 'dart:io';

import 'package:cattlemgr/data/cattle_csv.dart';
import 'package:cattlemgr/data/farm_controller.dart';
import 'package:cattlemgr/data/farm_database.dart';
import 'package:cattlemgr/main.dart';
import 'package:cattlemgr/models/cash.dart';
import 'package:cattlemgr/models/cattle.dart';
import 'package:cattlemgr/models/milk_math.dart';
import 'package:cattlemgr/models/stages.dart';
import 'package:cattlemgr/utils/date_formatting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _header = 'Name,Tag,Stage,AI Date,Check ,Due Date,Ai/Bull,D.O.B,Mother,Father,Lact.,Lact. Date\n';

Future<FarmController> _farm(String rows) async {
  final db = await FarmDatabase.openForTesting();
  addTearDown(db.close);
  await db.seedFirstRun(csvOverride: _header + rows);
  final farm = FarmController(db);
  await farm.refresh();
  return farm;
}

int _id(FarmController farm, String name) => farm.herd.firstWhere((c) => c.name == name).id!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  test('bundled sheet seeds 125 animals and matches the Total Cattle Count', () async {
    final csvText = File('assets/data/herd.csv').readAsStringSync();
    final db = await FarmDatabase.openForTesting();
    addTearDown(db.close);
    await db.seedFirstRun(csvOverride: csvText);
    final farm = FarmController(db);
    await farm.refresh();
    final counts = {for (final r in countRows) '${r.label}${r.warn ? '!' : ''}': farm.count(r.stages)};
    expect(counts, {
      'Milking': 27,
      'Dry': 22,
      'Cows': 49,
      'Milking & Pregnant': 4,
      'Dry & Pregnant': 17,
      'Pregnant': 21,
      'Milking & AI': 11,
      'Dry & AI': 5,
      'Dry!': 0,
      'AI': 16,
      'Heifers': 19,
      'F - Weaners': 27,
      'F - Calves': 11,
      'M - Weaners': 0,
      'M - Calves': 17,
      'Bulls': 2,
      'Total': 125,
    });
    final kajal = farm.herd.firstWhere((c) => c.name == 'Kajal');
    expect(kajal.tag, '3');
    expect(kajal.aiDate, '2026-10-18');
    expect(kajal.checkDate, '2027-01-01');
    expect(kajal.bull, 'Keshav.1');
    expect(kajal.lactNo, 4);
    expect(kajal.lactDate, '2026-10-03');
  });

  test('sheet dates and names are cleaned', () {
    expect(parseSheetDate('21/10/26.'), '2026-10-21');
    expect(parseSheetDate('4/1/2027'), '2027-01-04');
    expect(parseSheetDate('31/02/26'), isNull);
    expect(parseSheetDate(''), isNull);
    final rows = CattleCsv.parse(
      '${_header}Ananya ,96,milking,,,,,,,,3,30/09/26\n,,M-Calf,,,,,19/11/26,Toral,Keshav.1,,\n,,,,,,,,,,,\n',
    );
    expect(rows, hasLength(2));
    expect(rows[0].cattle.name, 'Ananya');
    expect(rows[0].cattle.stage, milking);
    expect(rows[1].cattle.displayName, 'No name');
    expect(rows[1].cattle.isMale, isTrue);
  });

  test('AI, check and calving follow the sheet rules', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\nNandi,8,Heifer,,,,,,,,,\n');
    final gauri = _id(farm, 'Gauri');
    await farm.logAi(gauri, DateTime(2026, 10, 18), 'Keshav.1');
    var c = farm.byId(gauri)!;
    expect(c.stage, milkAi);
    expect(c.checkDate, '2027-01-01'); // +75 days, same as the sheet
    await farm.checkResult(gauri, pregnant: true);
    c = farm.byId(gauri)!;
    expect(c.stage, milkPr);
    expect(c.dueDate, addDays('2026-10-18', 285));

    final calfId = await farm.calved(gauri, DateTime(2027, 7, 30), calfStage: fCalf, calfName: 'Gita');
    c = farm.byId(gauri)!;
    expect(c.stage, milking);
    expect(c.lactNo, 3);
    expect(c.lactDate, '2027-07-30');
    expect(c.aiDate, isNull);
    final calf = farm.byId(calfId!)!;
    expect(calf.stage, fCalf);
    expect(calf.mother, 'Gauri');
    expect(calf.father, 'Keshav.1');
    expect(calf.dob, '2027-07-30');

    final nandi = _id(farm, 'Nandi');
    await farm.logAi(nandi, DateTime(2026, 11, 1), 'Madhav');
    expect(farm.byId(nandi)!.stage, dryAi);
    await farm.checkResult(nandi, pregnant: false);
    expect(farm.byId(nandi)!.stage, heifer);
    expect(farm.byId(nandi)!.aiDate, isNull);
  });

  test('selling moves an animal to the sold archive and undo brings it back', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\nKeshav.1,,Bull,,,,,02/09/20,,,,\n');
    final bullId = _id(farm, 'Keshav.1');
    expect(farm.byId(bullId)!.sellLabel, 'Sell Bull');
    await farm.sell(bullId, DateTime(2026, 12, 4), 'Sold at mela');
    expect(farm.herd.map((c) => c.name), ['Gauri']);
    expect(farm.sold.single.soldDate, '2026-12-04');
    expect(farm.count({bull}), 0);
    await farm.undoSale(bullId);
    expect(farm.sold, isEmpty);
    expect(farm.herd, hasLength(2));
  });

  test('backup restores everything, including milk', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    final id = _id(farm, 'Gauri');
    await farm.saveDailyMilk(DateTime(2026, 12, 4), 40, 35.5);
    await farm.saveWeeklyMilk(DateTime(2026, 11, 29), {id: (morning: 4, evening: 3.5)});
    await farm.addHealth(id, 'Vaccination', DateTime(2026, 12, 1), DateTime(2026, 12, 6), 'FMD');
    expect(farm.reminders.map((r) => r.what), contains('Vaccination'));
    final backup = await farm.backupJson();
    await farm.sell(id, DateTime(2026, 12, 4), null);
    await farm.restoreJson(backup);
    expect(farm.herd.single.name, 'Gauri');
    expect((await farm.db.dailyMilk()).single['evening'], 35.5);
    expect((await farm.db.weeklyMilkForCow(id)).single['morning'], 4);
  });

  test('export CSV uses the sheet columns', () async {
    final farm = await _farm('Kajal,3,Milk-Ai,18/10/26,01/01/27,,Keshav.1,,,,4,03/10/26\n');
    final lines = farm.exportCsv().trim().split(RegExp(r'\r?\n'));
    expect(lines.first, startsWith('Name,Tag,Stage,AI Date,Check,Due Date,Ai/Bull'));
    expect(lines[1], startsWith('Kajal,3,Milk-Ai,18/10/26,01/01/27,,Keshav.1'));
    expect(CattleCsv.parse(farm.exportCsv()).single.cattle.aiDate, '2026-10-18');
  });

  test('heat check: back in heat counts a failed AI; calving keeps a lactation record', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    final gauri = _id(farm, 'Gauri');
    expect(farm.byId(gauri)!.label, 'Gauri (7)');
    await farm.logAi(gauri, today().subtract(const Duration(days: 15)), 'Madhav');
    expect(farm.reminders.map((r) => r.what), contains('Heat check'));
    await farm.heatResult(gauri, cameInHeat: true);
    expect(farm.byId(gauri)!.stage, milking);
    expect(farm.byId(gauri)!.aiDate, isNull);
    expect(farm.reminders.map((r) => r.what), isNot(contains('Heat check')));

    await farm.logAi(gauri, today().add(const Duration(days: 6)), 'Keshav.1');
    await farm.heatResult(gauri, cameInHeat: false);
    expect(farm.byId(gauri)!.stage, milkAi);
    await farm.checkResult(gauri, pregnant: true);
    final history = await farm.db.breedingHistory(gauri);
    expect(history.map((b) => b['result']), ['Pregnant', 'Repeat']);

    // Sunday evening milk in lactation 2, recorded as morning = evening.
    await farm.saveWeeklyMilk(DateTime(2026, 3, 1), {gauri: (morning: 5, evening: 5)});
    await farm.saveWeeklyMilk(DateTime(2026, 3, 8), {gauri: (morning: 4, evening: 4)});

    final calfId = await farm.calved(gauri, today().add(const Duration(days: 300)), calfStage: fCalf, calfName: 'Gita');
    final lacts = await farm.db.lactations(gauri);
    expect(lacts.map((l) => l['lact_no']), [3, 2]);
    expect(lacts.first['bull'], 'Keshav.1');
    expect(lacts.first['ai_attempts'], 2);
    expect(lacts.first['calf_id'], calfId);
    expect(lacts.last['calving_date'], '2026-01-01');
    expect(farm.offspringOf(farm.byId(gauri)!).single.name, 'Gita');
  });

  test('two AIs on the same day keep separate results; selling leaves the ward', () async {
    final farm = await _farm('Gauri,7,Heifer,,,,,,,,,\n');
    final gauri = _id(farm, 'Gauri');
    final day = DateTime(2026, 12, 4);
    await farm.logAi(gauri, day, 'Keshav.1');
    await farm.checkResult(gauri, pregnant: false);
    await farm.logAi(gauri, day, 'Madhav');
    expect(await farm.db.lastBull(gauri), 'Madhav');
    await farm.heatResult(gauri, cameInHeat: false);
    await farm.checkResult(gauri, pregnant: true);
    await farm.calved(gauri, DateTime(2027, 9, 15), calfStage: mCalf);
    final history = await farm.db.breedingHistory(gauri);
    expect(history.map((b) => '${b['bull']} ${b['result']} ${b['heat']} ${b['calving_date']}'), [
      'Madhav Pregnant No heat 2027-09-15',
      'Keshav.1 Empty null null',
    ]);
    await farm.setWard(gauri, 'Delivery');
    await farm.sell(gauri, day, null);
    await farm.undoSale(gauri);
    expect(farm.byId(gauri)!.ward, isNull);
  });

  test('vaccination for a whole group, with next due from settings', () async {
    final farm = await _farm(
      'Gauri,7,Milking,,,,,,,,2,01/01/26\nNandi,8,Heifer,,,,,,,,,\nChotu,,M-Calf,,,,,01/09/26,Gauri,Madhav,,\n',
    );
    expect(farm.nextDueDays('Deworming'), 60);
    expect(farm.nextDueDays('Vaccination'), 365);
    await farm.setNextDueDays(deworm: 90, vaccine: 180);
    expect(farm.nextDueDays('Deworming'), 90);
    final cows = farm.herd.where((c) => eventGroups['All Cows']!.contains(c.stage)).map((c) => c.id!);
    await farm.addHealthMany(cows, 'Deworming', DateTime(2026, 12, 1), DateTime(2027, 3, 1), null);
    expect(await farm.db.healthForCow(_id(farm, 'Gauri')), hasLength(1));
    expect(await farm.db.healthForCow(_id(farm, 'Nandi')), isEmpty);
    expect(farm.motherNames, containsAll(['Gauri', 'Nandi']));
    expect(farm.bullNames, ['Madhav']);
    await farm.setWard(_id(farm, 'Nandi'), 'ICU');
    expect(farm.wardCount('ICU'), 1);
  });

  test('a version 1 database upgrades without losing data', () async {
    final dir = await Directory.systemTemp.createTemp('cattle');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/v1.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE cattle (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL DEFAULT \'\', tag TEXT, stage TEXT NOT NULL, dob TEXT, mother TEXT, father TEXT, lact_no INTEGER, lact_date TEXT, ai_date TEXT, check_date TEXT, due_date TEXT, bull TEXT, comments TEXT, sold_date TEXT, sold_note TEXT, sort_order INTEGER NOT NULL DEFAULT 0)',
          );
          await db.execute(
            "CREATE TABLE breeding (id INTEGER PRIMARY KEY AUTOINCREMENT, cattle_id INTEGER NOT NULL, ai_date TEXT NOT NULL, bull TEXT, check_date TEXT, result TEXT NOT NULL DEFAULT 'Pending', due_date TEXT, calving_date TEXT)",
          );
          await db.execute(
            'CREATE TABLE daily_milk (date TEXT PRIMARY KEY, morning REAL NOT NULL DEFAULT 0, evening REAL NOT NULL DEFAULT 0)',
          );
          await db.execute(
            'CREATE TABLE weekly_milk (id INTEGER PRIMARY KEY AUTOINCREMENT, cattle_id INTEGER NOT NULL, date TEXT NOT NULL, morning REAL NOT NULL DEFAULT 0, evening REAL NOT NULL DEFAULT 0, UNIQUE(cattle_id, date))',
          );
          await db.execute(
            'CREATE TABLE health (id INTEGER PRIMARY KEY AUTOINCREMENT, cattle_id INTEGER NOT NULL, type TEXT NOT NULL, date TEXT NOT NULL, next_due TEXT, notes TEXT)',
          );
          await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');
          await db.insert('cattle', {
            'name': 'Kajal',
            'tag': '3',
            'stage': milkAi,
            'lact_no': 4,
            'lact_date': '2026-10-03',
            'ai_date': '2026-10-18',
          });
          await db.insert('breeding', {'cattle_id': 1, 'ai_date': '2026-10-18', 'bull': 'Keshav.1'});
          await db.insert('settings', {'key': 'seeded', 'value': '1'});
        },
      ),
    );
    await old.close();
    final db = await FarmDatabase.openAt(path);
    addTearDown(db.close);
    final kajal = (await db.allCattle()).single;
    expect(kajal.ward, isNull);
    expect((await db.lactations(kajal.id!)).single['lact_no'], 4);
    expect((await db.breedingHistory(kajal.id!)).single['heat'], 'No heat');
    expect(kajal.photo, isNull);
    expect(kajal.deceasedDate, isNull);
    expect(await db.cashEntries(), isEmpty);
    await db.saveCash(date: '2026-12-01', received: 10, paid: 0, particulars: 'Milk', party: 'Rajubhai');
    expect((await db.cashEntries()).single['party'], 'Rajubhai');
    await db.saveWeeklyMilk('2026-11-29', {kajal.id!: (morning: 6, evening: 5)}, estimated: {kajal.id!});
    expect((await db.weeklyMilkForCow(kajal.id!)).single['estimated'], 1);
  });

  test('a deceased calf leaves the herd but stays in its mother\'s offspring', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\nGauri Calf,70,F-Calf,,,,,01/11/26,Gauri,Madhav,,\n');
    final calf = _id(farm, 'Gauri Calf');
    final gauri = farm.byId(_id(farm, 'Gauri'))!;
    await farm.setWard(calf, 'ICU');
    expect(farm.count({fCalf}), 1);
    await farm.markDeceased(calf, DateTime(2026, 12, 1), 'Fever');
    expect(farm.herd.map((c) => c.name), isNot(contains('Gauri Calf')));
    expect(farm.count({fCalf}), 0);
    expect(farm.wardCount('ICU'), 0);
    expect(farm.deceased.single.deceasedNote, 'Fever');
    expect(farm.sold, isEmpty);
    expect(farm.offspringOf(gauri).single.isDeceased, isTrue);
    // Editing the dead calf (e.g. its name) keeps it deceased.
    await farm.save(Cattle.fromMap({...farm.byId(calf)!.toMap(), 'name': 'Gauri Calf 1'}));
    expect(farm.byId(calf)!.isDeceased, isTrue);
    await farm.undoDeceased(calf);
    expect(farm.count({fCalf}), 1);
    await farm.delete(calf);
    expect(farm.offspringOf(gauri), isEmpty);
  });

  test('Sunday morning comes from the Mon–Sat ratio; autofill uses past Sundays', () async {
    expect(morningRatio([(morning: 60, evening: 40), (morning: 0, evening: 40), (morning: 90, evening: 60)]), 1.5);
    expect(morningRatio([]), 1);
    expect(movingAverage([10, 8, 6, 4, 100]), 7);
    expect(movingAverage([]), isNull);

    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\nKajal,3,Milking,,,,,,,,4,03/10/26\n');
    final sunday = DateTime(2026, 11, 29);
    expect(await farm.morningRatioFor(sunday), 1); // no daily totals yet
    for (var d = 23; d <= 28; d++) {
      await farm.saveDailyMilk(DateTime(2026, 11, d), 120, 100); // Mon–Sat
    }
    await farm.saveDailyMilk(DateTime(2026, 11, 22), 500, 100); // the Sunday before: not counted
    expect(await farm.morningRatioFor(sunday), closeTo(1.2, 1e-9));

    final gauri = _id(farm, 'Gauri');
    for (final (date, evening) in [
      ('2026-11-01', 4.0),
      ('2026-11-08', 6.0),
      ('2026-11-15', 8.0),
      ('2026-11-22', 10.0),
    ]) {
      await farm.saveWeeklyMilk(DateTime.parse(date), {gauri: (morning: evening, evening: evening)});
    }
    await farm.saveWeeklyMilk(DateTime.parse('2026-10-25'), {gauri: (morning: 100, evening: 100)});
    final guess = await farm.estimateEvenings(sunday);
    expect(guess[gauri], 7); // last 4 Sundays only
    expect(guess.containsKey(_id(farm, 'Kajal')), isFalse);
  });

  test('lactation total milk by the test interval method', () {
    // Calved 1 Nov; Sundays 8, 15 and 22 Nov at 10, 12 and 8 L/day.
    final tests = [
      (date: '2026-11-08', litres: 10.0),
      (date: '2026-11-15', litres: 12.0),
      (date: '2026-11-22', litres: 8.0),
    ];
    // 7×10 + 7×11 + 7×10 + 3.5×8 once the lactation is over.
    final done = lactationTotal(calving: '2026-11-01', tests: tests, ongoing: false)!;
    expect(done.total, 70 + 77 + 70 + 28);
    // Still milking: last Sunday's yield up to today, at most a week.
    final now = lactationTotal(calving: '2026-11-01', tests: tests, ongoing: true, asOf: '2026-11-25')!;
    expect(now.total, 70 + 77 + 70 + 24);
    expect(now.days, 24);
    expect(lactationTotal(calving: '2026-11-01', tests: const [], ongoing: true), isNull);
  });

  test('cash party: saved, searched with particulars and carried in the CSV', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    await farm.saveCash(const CashEntry(date: '2026-12-01', received: 5100, particulars: 'Milk', party: 'Rajubhai'));
    await farm.saveCash(const CashEntry(date: '2026-12-02', paid: 1500, particulars: 'Diesel', party: 'Pump'));
    expect(farm.cashParties, containsAll(['Rajubhai', 'Pump']));
    expect(farm.cash.where((e) => e.matches('raju')).single.particulars, 'Milk');
    expect(farm.cash.where((e) => e.matches('dies')).single.party, 'Pump');
    expect(farm.cash.where((e) => e.matches('')), hasLength(2));
    final csvText = farm.exportCashCsv();
    expect(csvText, contains('01/12/2026,5100,,Milk,Rajubhai'));
    final again = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    expect(await again.importCashCsv(csvText), 2);
    expect(again.cash.map((e) => e.party), containsAll(['Rajubhai', 'Pump']));
  });

  test('a ward list shares as its name then one cow per line', () async {
    final farm = await _farm(
      'Gauri,7,Milking,,,,,,,,2,01/01/26\nKajal,3,Milking,,,,,,,,4,03/10/26\nNo Tag,,Dry,,,,,,,,1,01/01/25\n',
    );
    await farm.setWard(_id(farm, 'Gauri'), 'Pregnancy');
    await farm.setWard(_id(farm, 'No Tag'), 'Pregnancy');
    expect(farm.wardShareText('Pregnancy'), '${wardInfo('Pregnancy')!.label}\n\nGauri 7\nNo Tag');
  });

  test('cash book totals, CSV import from the sheet and export', () async {
    final farm = await _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    const sheet =
        'Bal: 38660,"2,123,907.00","2,085,247.00",\n'
        'Date,Received,Paid,Particulars\n'
        '29/12/2025,"111,000.00",,Cash Software\n'
        '30/12/2025,,2000,Rambhai upad\n'
        '30/12/2025,435,,Chhash\n'
        ',,,\n';
    expect(await farm.importCashCsv(sheet), 3);
    expect(farm.cash.first.date, '2025-12-30');
    final balance = farm.cash.fold<double>(0, (t, e) => t + e.received - e.paid);
    expect(balance, 109435);
    expect(rupees(2123907), '21,23,907');
    expect(rupees(38660.5), '38,660.50');
    expect(farm.cashParticulars, containsAll(['Chhash', 'Cash Software']));
    final out = farm.exportCashCsv().trim().split(RegExp(r'\r?\n'));
    expect(out[0], startsWith('Bal: 109435,111435,2000'));
    expect(out[2], '29/12/2025,111000,,Cash Software,');
    await farm.deleteCash(farm.cash.first.id!);
    expect(farm.cash, hasLength(2));
  });

  test('photos are kept in the app folder and travel with the backup', () async {
    final dir = await Directory.systemTemp.createTemp('cattle-photos');
    addTearDown(() => dir.delete(recursive: true));
    final db = await FarmDatabase.openForTesting(dataDir: dir.path);
    addTearDown(db.close);
    await db.seedFirstRun(csvOverride: '${_header}Gauri,7,Milking,,,,,,,,2,01/01/26\n');
    final farm = FarmController(db);
    await farm.refresh();
    final id = _id(farm, 'Gauri');
    final picked = File('${dir.path}/picked.jpg')..writeAsBytesSync([1, 2, 3, 4]);
    await farm.setPhoto(id, picked.path);
    final first = farm.photoFile(farm.byId(id)!)!;
    expect(first.readAsBytesSync(), [1, 2, 3, 4]);
    await farm.saveCash(const CashEntry(date: '2026-12-05', paid: 1500, particulars: 'Diesel'));
    final backup = await farm.backupJson();

    await farm.removePhoto(id);
    expect(first.existsSync(), isFalse);
    await farm.restoreJson(backup);
    expect(farm.photoFile(farm.byId(id)!)!.readAsBytesSync(), [1, 2, 3, 4]);
    expect(farm.cash.single.particulars, 'Diesel');
  });

  test('coming-up reminders share as one line each', () async {
    final farm = await _farm('Kajal,3,Milk-Ai,18/10/26,${displayDate(isoDate(today()))},,Keshav.1,,,,4,03/10/26\n');
    final text = farm.shareText(farm.reminders.where((r) => r.what == 'Check'));
    expect(text, 'Check Kajal 3 ${displayDate(isoDate(today()))}');
  });

  group('screens opened from the shell', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<FarmController> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final farm = (await tester.runAsync(
        () => _farm('Gauri,7,Milking,,,,,,,,2,01/01/26\nKajal,3,Milk-Ai,18/10/26,01/01/27,,Keshav.1,,,,4,03/10/26\n'),
      ))!;
      await tester.pumpWidget(CattleManagerApp(controller: farm));
      await settle(tester);
      return farm;
    }

    testWidgets('cow card opens from the home search', (tester) async {
      await start(tester);
      expect(find.text('Herd'), findsNothing);
      await tester.tap(find.text('Search name or tag'));
      await settle(tester);
      expect(find.text('Gauri'), findsOneWidget);
      await tester.tap(find.text('Kajal'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Check: Pregnant'), findsOneWidget);
      expect(find.text('Sell Cow'), findsNothing);
      expect(find.text('Lactations'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.edit));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Sell Cow'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Sell Cow'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      expect(find.text('Add photo'), findsOneWidget);
    });

    testWidgets('Add Event gives a deworming to all cows at once', (tester) async {
      final farm = await start(tester);
      await tester.scrollUntilVisible(find.text('Add'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Add'));
      await settle(tester);
      await tester.tap(find.text('Add Event'));
      await settle(tester);
      await tester.tap(find.text('Deworming'));
      await settle(tester);
      expect(find.text(displayDate(isoDate(today().add(const Duration(days: 60))))), findsOneWidget);
      await tester.tap(find.text('All Cows'));
      await settle(tester);
      expect(find.text('2 cattle selected'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final rows = (await tester.runAsync(() => farm.db.healthForCow(_id(farm, 'Kajal'))))!;
      expect(rows.single['type'], 'Deworming');
    });

    testWidgets('a new cow can be added', (tester) async {
      final farm = await start(tester);
      await tester.scrollUntilVisible(find.text('Add'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Add'));
      await settle(tester);
      await tester.tap(find.text('Add Cattle'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Nandini');
      await tester.enterText(find.widgetWithText(TextField, 'Mother'), 'Ga');
      await settle(tester);
      await tester.tap(find.text('Gauri'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Tag'), '200');
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(farm.herd.map((c) => c.name), contains('Nandini'));
      expect(farm.herd.firstWhere((c) => c.name == 'Nandini').mother, 'Gauri');
    });

    testWidgets('Cow Wise Entry opens and saves', (tester) async {
      final farm = await start(tester);
      await tester.tap(find.text('Milk').last);
      await settle(tester);
      await tester.tap(find.text('Cow Wise Entry'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Evening (L)').first, '5');
      await tester.tap(find.text('Save'));
      await settle(tester);
      final id = _id(farm, 'Gauri');
      final rows = (await tester.runAsync(() => farm.db.weeklyMilkForCow(id)))!;
      expect(rows.single['morning'], 5);
    });

    testWidgets('Cash tab: add a payment and see the balance', (tester) async {
      final farm = await start(tester);
      await tester.tap(find.text('Cash').last);
      await settle(tester);
      await tester.tap(find.text('Add').last);
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '5100');
      await tester.enterText(find.widgetWithText(TextField, 'Particulars'), 'Rajubhai milk');
      await tester.tap(find.text('Save & add another'));
      await settle(tester);
      await tester.tap(find.text('Paid'));
      await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '1500');
      await tester.enterText(find.widgetWithText(TextField, 'Particulars'), 'Diesel');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(farm.cash.map((e) => e.particulars), containsAll(['Rajubhai milk', 'Diesel']));
      expect(find.text('3,600'), findsOneWidget); // Bal
      expect(find.text('Diesel'), findsOneWidget);
      tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).clearSnackBars();
      await settle(tester);
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '400');
      await tester.enterText(find.widgetWithText(TextField, 'Party'), 'Rajubhai');
      await tester.enterText(find.widgetWithText(TextField, 'Particulars'), 'Chhash');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(farm.cash.firstWhere((e) => e.particulars == 'Chhash').party, 'Rajubhai');
      // Searching by party updates the totals on top.
      await tester.enterText(find.widgetWithText(TextField, 'Search Party/Particulars'), 'raju');
      await settle(tester);
      expect(find.text('400'), findsWidgets); // Bal and Received
      expect(find.text('Diesel'), findsNothing);
    });

    testWidgets('Coming up can be selected and shared', (tester) async {
      final farm = await start(tester);
      await tester.runAsync(() => farm.logAi(_id(farm, 'Gauri'), today().subtract(const Duration(days: 15)), 'Madhav'));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Select'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Select'));
      await settle(tester);
      expect(find.byType(Checkbox), findsWidgets);
      await tester.tap(find.text('All'));
      await settle(tester);
      expect(find.textContaining('Share '), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('home count row opens its list', (tester) async {
      await start(tester);
      await tester.tap(find.text('Milking & AI'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Kajal'), findsOneWidget);
    });

    testWidgets('More sits at the top right of Home, not in the tabs', (tester) async {
      await start(tester);
      expect(find.widgetWithText(NavigationDestination, 'More'), findsNothing);
      await tester.tap(find.byTooltip('More'));
      await settle(tester);
      expect(find.text('Deceased cattle (0)'), findsOneWidget);
      expect(find.text('Sold cattle (0)'), findsOneWidget);
    });

    testWidgets('pregnant cows are listed by due date, earliest first', (tester) async {
      final farm = (await tester.runAsync(
        () => _farm(
          'Late,1,Milk-Pr,01/03/26,,20/12/26,,,,,2,01/01/25\n'
          'Early,2,Dry-Pr,01/03/26,,05/12/26,,,,,2,01/01/25\n'
          'Middle,3,Milk-Pr,01/03/26,,10/12/26,,,,,2,01/01/25\n',
        ),
      ))!;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(CattleManagerApp(controller: farm));
      await settle(tester);
      await tester.tap(find.text('Pregnant'));
      await settle(tester);
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('Early'), lessThan(y('Middle')));
      expect(y('Middle'), lessThan(y('Late')));
    });

    testWidgets('a ward page has a share button', (tester) async {
      final farm = await start(tester);
      await tester.runAsync(() => farm.setWard(_id(farm, 'Kajal'), 'ICU'));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('ICU Ward'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('ICU Ward'));
      await settle(tester);
      expect(find.byTooltip('Share list (WhatsApp)'), findsOneWidget);
      expect(find.text('Kajal'), findsOneWidget);
    });
  });

  testWidgets('home shows the count table', (tester) async {
    final farm = await tester.runAsync(() => _farm('Gauri,7,Milk-Pr,,,,,,,,2,01/01/26\n'));
    await tester.pumpWidget(CattleManagerApp(controller: farm));
    await tester.pumpAndSettle();
    expect(find.text('Total Cattle Count'), findsOneWidget);
    expect(find.text('Milking & Pregnant'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
