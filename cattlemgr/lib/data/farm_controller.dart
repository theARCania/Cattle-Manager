import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import 'cattle_csv.dart';
import 'farm_database.dart';

class Reminder {
  const Reminder(this.date, this.what, this.cattleId, this.label);

  final String date;
  final String what;
  final int cattleId;
  final String label;

  bool get overdue => date.compareTo(isoDate(today())) < 0;
}

class FarmController extends ChangeNotifier {
  FarmController(this.db);

  final FarmDatabase db;
  List<Cattle> _all = [];
  List<Reminder> reminders = [];

  static Future<FarmController> initialize(FarmDatabase db) async {
    await db.seedFirstRun();
    final controller = FarmController(db);
    await controller.refresh();
    return controller;
  }

  /// Active herd, grouped by stage in the sheet's order.
  List<Cattle> get herd {
    final order = {for (var i = 0; i < stages.length; i++) stages[i].short: i};
    final list = _all.where((c) => !c.isSold).toList()
      ..sort((a, b) {
        final byStage = (order[a.stage] ?? 99).compareTo(order[b.stage] ?? 99);
        return byStage != 0 ? byStage : a.sortOrder.compareTo(b.sortOrder);
      });
    return list;
  }

  List<Cattle> get sold =>
      _all.where((c) => c.isSold).toList()..sort((a, b) => b.soldDate!.compareTo(a.soldDate!));

  int count(Set<String> stageSet) => _all.where((c) => !c.isSold && stageSet.contains(c.stage)).length;

  Cattle? byId(int id) {
    for (final c in _all) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> refresh() async {
    _all = await db.allCattle();
    final now = today();
    final week = isoDate(now.add(const Duration(days: 7)));
    final fortnight = isoDate(now.add(const Duration(days: 14)));
    final list = <Reminder>[];
    for (final c in _all.where((c) => !c.isSold)) {
      final label = c.tag == null ? c.displayName : '${c.displayName} (${c.tag})';
      if (aiStages.contains(c.stage) && c.checkDate != null && c.checkDate!.compareTo(week) <= 0) {
        list.add(Reminder(c.checkDate!, 'Check', c.id!, label));
      }
      if (pregnantStages.contains(c.stage) && c.dueDate != null && c.dueDate!.compareTo(fortnight) <= 0) {
        list.add(Reminder(c.dueDate!, 'Due', c.id!, label));
      }
    }
    for (final h in await db.healthDue(week)) {
      final name = (h['name'] as String?)?.trim() ?? '';
      final tag = h['tag'] as String?;
      list.add(Reminder(
        h['next_due']! as String,
        h['type']! as String,
        (h['cattle_id']! as num).toInt(),
        '${name.isEmpty ? 'No name' : name}${tag == null ? '' : ' ($tag)'}',
      ));
    }
    list.sort((a, b) => a.date.compareTo(b.date));
    reminders = list;
    notifyListeners();
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    final result = await action();
    await refresh();
    return result;
  }

  Future<int> save(Cattle c) => _run(() => db.saveCattle(c));
  Future<void> delete(int id) => _run(() => db.deleteCattle(id));
  Future<void> setStage(int id, String stage) => _run(() => db.setStage(id, stage));
  Future<void> sell(int id, DateTime date, String? note) => _run(() => db.sell(id, isoDate(date), note));
  Future<void> undoSale(int id) => _run(() => db.undoSale(id));
  Future<void> logAi(int id, DateTime date, String bull) => _run(() => db.logAi(id, isoDate(date), bull));
  Future<void> checkResult(int id, {required bool pregnant}) =>
      _run(() => db.checkResult(id, pregnant: pregnant));
  Future<int?> calved(int id, DateTime date, {String? calfStage, String? calfName, String? calfTag}) =>
      _run(() => db.calved(id, isoDate(date), calfStage: calfStage, calfName: calfName, calfTag: calfTag));
  Future<void> addHealth(int id, String type, DateTime date, DateTime? nextDue, String? notes) => _run(
    () => db.addHealth(id, type, isoDate(date), nextDue == null ? null : isoDate(nextDue), notes),
  );
  Future<void> deleteHealth(int recordId) => _run(() => db.deleteHealth(recordId));

  Future<void> saveDailyMilk(DateTime date, double morning, double evening) =>
      db.saveDailyMilk(isoDate(date), morning, evening).then((_) => notifyListeners());

  Future<void> saveWeeklyMilk(DateTime date, Map<int, ({double morning, double evening})> entries) =>
      db.saveWeeklyMilk(isoDate(date), entries).then((_) => notifyListeners());

  String exportCsv() => CattleCsv.export(herd);

  Future<String> backupJson() async => const JsonEncoder.withIndent(' ').convert({
    'format': 'cattle-manager-v2',
    'created': DateTime.now().toIso8601String(),
    ...await db.exportAll(),
  });

  Future<void> restoreJson(String text) async {
    final data = jsonDecode(text);
    if (data is! Map<String, Object?> || data['format'] != 'cattle-manager-v2') {
      throw const FormatException('This is not a Cattle Manager backup file.');
    }
    await _run(() => db.restoreAll(data));
  }
}
