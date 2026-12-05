import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/cash.dart';
import '../models/cattle.dart';
import '../models/milk_math.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import 'cash_csv.dart';
import 'cattle_csv.dart';
import 'farm_database.dart';

class Reminder {
  const Reminder(this.date, this.what, this.cattleId, this.label);

  final String date;
  final String what;
  final int cattleId;
  final String label;

  /// Identity for selecting reminders on the home screen.
  String get key => '$what|$cattleId|$date';

  bool get overdue => date.compareTo(isoDate(today())) < 0;
}

class FarmController extends ChangeNotifier {
  FarmController(this.db);

  final FarmDatabase db;
  List<Cattle> _all = [];
  List<Reminder> reminders = [];
  int dewormDays = defaultDewormDays;
  int vaccineDays = defaultVaccineDays;

  /// Auto-filled "next due" gap for a health type (null: pick by hand).
  int? nextDueDays(String type) => switch (type) {
    'Deworming' => dewormDays,
    'Vaccination' => vaccineDays,
    _ => null,
  };

  Future<void> setNextDueDays({required int deworm, required int vaccine}) async {
    await db.setIntSetting('deworm_days', deworm);
    await db.setIntSetting('vaccine_days', vaccine);
    dewormDays = deworm;
    vaccineDays = vaccine;
    notifyListeners();
  }

  /// Every animal ever recorded (herd and sold), e.g. for parent suggestions.
  List<Cattle> get everyone => List.unmodifiable(_all);

  /// Calves of [mother] (matched by name or tag in the Mother column).
  List<Cattle> offspringOf(Cattle mother) =>
      _all.where((c) => c.id != mother.id && mother.isNamed(c.mother)).toList()
        ..sort((a, b) => (b.dob ?? '').compareTo(a.dob ?? ''));

  /// Suggestions for the Mother field: every female's name.
  List<String> get motherNames =>
      _sortedUnique(_all.where((c) => !c.isMale && c.name.trim().isNotEmpty).map((c) => c.name.trim()));

  /// Suggestions for Father / Ai-Bull: bulls in the herd plus every bull or
  /// semen name already used.
  List<String> get bullNames => _sortedUnique([
    for (final c in _all) ...[
      if (c.stage == bull && c.name.trim().isNotEmpty) c.name.trim(),
      ?c.father?.trim(),
      ?c.bull?.trim(),
    ],
  ]);

  static List<String> _sortedUnique(Iterable<String> names) {
    final seen = <String>{};
    final list = [
      for (final n in names)
        if (n.isNotEmpty && seen.add(n.toLowerCase())) n,
    ];
    return list..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  int wardCount(String ward) => _all.where((c) => !c.isGone && c.ward == ward).length;

  static Future<FarmController> initialize(FarmDatabase db) async {
    await db.seedFirstRun();
    final controller = FarmController(db);
    await controller.refresh();
    return controller;
  }

  /// Active herd, grouped by stage in the sheet's order.
  List<Cattle> get herd {
    final order = {for (var i = 0; i < stages.length; i++) stages[i].short: i};
    final list = _all.where((c) => !c.isGone).toList()
      ..sort((a, b) {
        final byStage = (order[a.stage] ?? 99).compareTo(order[b.stage] ?? 99);
        return byStage != 0 ? byStage : a.sortOrder.compareTo(b.sortOrder);
      });
    return list;
  }

  List<Cattle> get sold => _all.where((c) => c.isSold).toList()..sort((a, b) => b.soldDate!.compareTo(a.soldDate!));

  List<Cattle> get deceased =>
      _all.where((c) => c.isDeceased && !c.isSold).toList()..sort((a, b) => b.deceasedDate!.compareTo(a.deceasedDate!));

  int count(Set<String> stageSet) => _all.where((c) => !c.isGone && stageSet.contains(c.stage)).length;

  Cattle? byId(int id) {
    for (final c in _all) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ------------------------------------------------------------ reminders

  /// Lines to send on WhatsApp: "Check Kajal 3 01/01/27".
  String shareText(Iterable<Reminder> list) => [
    for (final r in list)
      [r.what, byId(r.cattleId)?.displayName ?? r.label, ?byId(r.cattleId)?.tag, displayDate(r.date)].join(' '),
  ].join('\n');

  /// The cows in a ward, to tell the workers on WhatsApp:
  /// "ICU Ward", a blank line, then "Name Tag" per line.
  String wardShareText(String ward) => [
    wardInfo(ward)?.label ?? ward,
    '',
    for (final c in herd.where((c) => c.ward == ward)) [c.displayName, ?c.tag].join(' '),
  ].join('\n');

  // --------------------------------------------------------------- photos

  Directory? get _photoDir => db.dataDir == null ? null : Directory(p.join(db.dataDir!, 'photos'));

  File? photoFile(Cattle c) => c.photo == null || _photoDir == null ? null : File(p.join(_photoDir!.path, c.photo!));

  /// Copies the picked image into the app's own folder and links it to the cow.
  Future<void> setPhoto(int id, String sourcePath) async {
    final dir = _photoDir;
    if (dir == null) throw StateError('No folder for photos');
    await dir.create(recursive: true);
    final ext = p.extension(sourcePath).isEmpty ? '.jpg' : p.extension(sourcePath).toLowerCase();
    final name = '$id-${DateTime.now().millisecondsSinceEpoch}$ext';
    await File(sourcePath).copy(p.join(dir.path, name));
    await _deletePhotoFile(byId(id));
    await _run(() => db.setPhoto(id, name));
  }

  Future<void> removePhoto(int id) async {
    await _deletePhotoFile(byId(id));
    await _run(() => db.setPhoto(id, null));
  }

  Future<void> _deletePhotoFile(Cattle? c) async {
    final f = c == null ? null : photoFile(c);
    if (f != null && await f.exists()) await f.delete();
  }

  // ----------------------------------------------------------------- cash

  List<CashEntry> cash = [];

  Future<void> saveCash(CashEntry e) => _run(
    () => db.saveCash(
      id: e.id,
      date: e.date,
      received: e.received,
      paid: e.paid,
      particulars: e.particulars,
      party: e.party,
    ),
  );
  Future<void> deleteCash(int id) => _run(() => db.deleteCash(id));

  /// Adds the sheet's lines; returns how many were added.
  Future<int> importCashCsv(String text) async {
    final entries = CashCsv.parse(text);
    await _run(
      () => db.importCash([
        for (final e in entries)
          {'date': e.date, 'received': e.received, 'paid': e.paid, 'particulars': e.particulars, 'party': e.party},
      ]),
    );
    return entries.length;
  }

  String exportCashCsv() => CashCsv.export(cash);

  /// Past particulars, most used first, for suggestions while typing.
  List<String> get cashParticulars => _byUse(cash.map((e) => e.particulars));

  /// Past parties, most used first.
  List<String> get cashParties => _byUse(cash.map((e) => e.party));

  static List<String> _byUse(Iterable<String> values) {
    final counts = <String, int>{};
    for (final v in values) {
      final t = v.trim();
      if (t.isNotEmpty) counts[t] = (counts[t] ?? 0) + 1;
    }
    return counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  Future<void> refresh() async {
    _all = await db.allCattle();
    cash = (await db.cashEntries()).map(CashEntry.fromMap).toList();
    dewormDays = await db.intSetting('deworm_days') ?? defaultDewormDays;
    vaccineDays = await db.intSetting('vaccine_days') ?? defaultVaccineDays;
    final now = today();
    final week = isoDate(now.add(const Duration(days: 7)));
    final fortnight = isoDate(now.add(const Duration(days: 14)));
    final list = <Reminder>[];
    for (final c in _all.where((c) => !c.isGone)) {
      final label = c.tag == null ? c.displayName : '${c.displayName} (${c.tag})';
      if (aiStages.contains(c.stage) && c.checkDate != null && c.checkDate!.compareTo(week) <= 0) {
        list.add(Reminder(c.checkDate!, 'Check', c.id!, label));
      }
      if (pregnantStages.contains(c.stage) && c.dueDate != null && c.dueDate!.compareTo(fortnight) <= 0) {
        list.add(Reminder(c.dueDate!, 'Due', c.id!, label));
      }
    }
    for (final h in await db.pendingHeatChecks()) {
      final heatDate = addDays(h['ai_date']! as String, heatDays);
      if (heatDate.compareTo(week) > 0) continue;
      final name = (h['name'] as String?)?.trim() ?? '';
      final tag = h['tag'] as String?;
      list.add(
        Reminder(
          heatDate,
          'Heat check',
          (h['cattle_id']! as num).toInt(),
          '${name.isEmpty ? 'No name' : name}${tag == null ? '' : ' ($tag)'}',
        ),
      );
    }
    for (final h in await db.healthDue(week)) {
      final name = (h['name'] as String?)?.trim() ?? '';
      final tag = h['tag'] as String?;
      list.add(
        Reminder(
          h['next_due']! as String,
          h['type']! as String,
          (h['cattle_id']! as num).toInt(),
          '${name.isEmpty ? 'No name' : name}${tag == null ? '' : ' ($tag)'}',
        ),
      );
    }
    list.removeWhere((r) => byId(r.cattleId)?.isGone ?? false);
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
  Future<void> delete(int id) async {
    await _deletePhotoFile(byId(id));
    await _run(() => db.deleteCattle(id));
  }

  Future<void> setStage(int id, String stage) => _run(() => db.setStage(id, stage));
  Future<void> setWard(int id, String? ward) => _run(() => db.setWard(id, ward));
  Future<void> heatResult(int id, {required bool cameInHeat}) => _run(() => db.heatResult(id, cameInHeat: cameInHeat));
  Future<void> sell(int id, DateTime date, String? note) => _run(() => db.sell(id, isoDate(date), note));
  Future<void> undoSale(int id) => _run(() => db.undoSale(id));
  Future<void> markDeceased(int id, DateTime date, String? note) =>
      _run(() => db.markDeceased(id, isoDate(date), note));
  Future<void> undoDeceased(int id) => _run(() => db.undoDeceased(id));
  Future<void> logAi(int id, DateTime date, String bull) => _run(() => db.logAi(id, isoDate(date), bull));
  Future<void> checkResult(int id, {required bool pregnant}) => _run(() => db.checkResult(id, pregnant: pregnant));
  Future<int?> calved(int id, DateTime date, {String? calfStage, String? calfName, String? calfTag}) =>
      _run(() => db.calved(id, isoDate(date), calfStage: calfStage, calfName: calfName, calfTag: calfTag));
  Future<void> addHealth(int id, String type, DateTime date, DateTime? nextDue, String? notes) =>
      _run(() => db.addHealth(id, type, isoDate(date), nextDue == null ? null : isoDate(nextDue), notes));
  Future<void> addHealthMany(Iterable<int> ids, String type, DateTime date, DateTime nextDue, String? notes) =>
      _run(() => db.addHealthMany(ids, type, isoDate(date), isoDate(nextDue), notes));
  Future<void> deleteHealth(int recordId) => _run(() => db.deleteHealth(recordId));

  Future<void> saveDailyMilk(DateTime date, double morning, double evening) =>
      db.saveDailyMilk(isoDate(date), morning, evening).then((_) => notifyListeners());

  Future<void> saveWeeklyMilk(
    DateTime date,
    Map<int, ({double morning, double evening})> entries, {
    Set<int> estimated = const {},
  }) => db.saveWeeklyMilk(isoDate(date), entries, estimated: estimated).then((_) => notifyListeners());

  /// Morning ÷ evening for [sunday], from the herd's daily totals Mon–Sat
  /// before it; falls back to the last 30 days, then to 1.
  Future<double> morningRatioFor(DateTime sunday) async {
    ({double morning, double evening}) row(Map<String, Object?> m) =>
        (morning: (m['morning'] as num).toDouble(), evening: (m['evening'] as num).toDouble());
    final day = isoDate(sunday);
    final week = (await db.dailyMilkBetween(addDays(day, -6), addDays(day, -1))).map(row).toList();
    if (week.any((d) => d.morning > 0 && d.evening > 0)) return morningRatio(week);
    return morningRatio((await db.dailyMilkBetween(addDays(day, -30), day)).map(row));
  }

  /// Each cow's estimated Sunday evening: the average of her last [weeks]
  /// Sunday evenings before [sunday].
  Future<Map<int, double>> estimateEvenings(DateTime sunday, {int weeks = 4}) async {
    final byCow = <int, List<double>>{};
    for (final m in await db.weeklyMilkBefore(isoDate(sunday))) {
      byCow.putIfAbsent((m['cattle_id']! as num).toInt(), () => []).add((m['evening']! as num).toDouble());
    }
    return {for (final e in byCow.entries) e.key: ?movingAverage(e.value, weeks: weeks)};
  }

  String exportCsv() => CattleCsv.export(herd);

  /// Everything, photos included (as base64), in one file.
  Future<String> backupJson() async {
    final photos = <String, String>{};
    for (final c in _all) {
      final f = photoFile(c);
      if (f != null && await f.exists()) photos[c.photo!] = base64Encode(await f.readAsBytes());
    }
    return const JsonEncoder.withIndent(' ').convert({
      'format': 'cattle-manager-v2',
      'created': DateTime.now().toIso8601String(),
      ...await db.exportAll(),
      'photos': photos,
    });
  }

  Future<void> restoreJson(String text) async {
    final data = jsonDecode(text);
    if (data is! Map<String, Object?> || data['format'] != 'cattle-manager-v2') {
      throw const FormatException('This is not a Krishna Gir Gaushala backup file.');
    }
    final photos = data['photos'];
    final dir = _photoDir;
    if (photos is Map && dir != null) {
      await dir.create(recursive: true);
      for (final e in photos.entries) {
        await File(p.join(dir.path, p.basename('${e.key}'))).writeAsBytes(base64Decode('${e.value}'));
      }
    }
    await _run(() => db.restoreAll(data));
  }
}
