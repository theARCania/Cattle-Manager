import 'dart:io';

import 'package:cattlemgr/data/cattle_csv.dart';
import 'package:cattlemgr/data/farm_controller.dart';
import 'package:cattlemgr/data/farm_database.dart';
import 'package:cattlemgr/main.dart';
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
    final rows = CattleCsv.parse('${_header}Ananya ,96,milking,,,,,,,,3,30/09/26\n,,M-Calf,,,,,19/11/26,Toral,Keshav.1,,\n,,,,,,,,,,,\n');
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

  testWidgets('home shows the count table', (tester) async {
    final farm = await tester.runAsync(() => _farm('Gauri,7,Milk-Pr,,,,,,,,2,01/01/26\n'));
    await tester.pumpWidget(CattleManagerApp(controller: farm));
    await tester.pumpAndSettle();
    expect(find.text('Total Cattle Count'), findsOneWidget);
    expect(find.text('Milking & Pregnant'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
