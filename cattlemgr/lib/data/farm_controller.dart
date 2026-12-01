import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/cattle.dart';
import 'cattle_csv.dart';
import 'farm_database.dart';

class FarmController extends ChangeNotifier {
  FarmController(this.database);

  final FarmDatabase database;
  List<Cattle> cattle = [];
  List<Map<String, Object?>> alerts = [];
  bool isLoading = true;

  static Future<FarmController> initialize(FarmDatabase database) async {
    final controller = FarmController(database);
    await database.seedFirstRun();
    await controller.refresh();
    return controller;
  }

  Future<void> refresh() async {
    isLoading = true;
    notifyListeners();
    cattle = await database.getCattle();
    alerts = await database.getUpcomingAlerts(DateTime.now());
    isLoading = false;
    notifyListeners();
  }

  Future<void> saveCattle(Cattle animal) async {
    await database.saveCattle(animal);
    await refresh();
  }

  Future<int> importCsv(String contents) async {
    final records = CattleCsv.parse(contents);
    if (records.isEmpty) throw const FormatException('No cattle rows found.');
    final count = await database.importRecords(records);
    await refresh();
    return count;
  }

  Future<void> logAi({
    required String cattleId,
    required DateTime aiDate,
    required String bull,
  }) async {
    await database.recordAi(
      cattleId: cattleId,
      aiDate: isoDate(aiDate),
      bull: bull.trim(),
      pdDate: isoDate(aiDate.add(const Duration(days: 65))),
    );
    await refresh();
  }

  Future<void> logPdResult(
    int recordId,
    String result,
    DateTime aiDate, {
    DateTime? expectedCalvingDate,
  }) async {
    await database.recordPdResult(
      recordId: recordId,
      result: result,
      expectedCalvingDate: result == 'Pregnant'
          ? isoDate(
              expectedCalvingDate ?? aiDate.add(const Duration(days: 283)),
            )
          : null,
    );
    await refresh();
  }

  Future<void> logCalving({
    required int recordId,
    required DateTime date,
    required String? calfGender,
    required String? calfName,
    required String? calfTag,
    required String? comments,
  }) async {
    await database.recordCalving(
      recordId: recordId,
      actualDate: isoDate(date),
      calfGender: calfGender,
      calfName: calfName,
      calfTag: calfTag,
      comments: comments,
    );
    await refresh();
  }

  Future<void> saveMilking(
    DateTime date,
    Map<String, ({double am, double pm})> entries,
  ) async {
    await database.saveMilkingLogs(date: isoDate(date), entries: entries);
    await refresh();
  }

  Future<void> addMedicalRecord({
    required String cattleId,
    required String type,
    required String title,
    required DateTime date,
    required DateTime? nextDueDate,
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
    required DateTime date,
    required DateTime? nextDueDate,
    required String? notes,
  }) async {
    await database.addMedicalRecordsBatch(
      cattleIds: cattleIds,
      type: type,
      title: title,
      date: isoDate(date),
      nextDueDate: nextDueDate == null ? null : isoDate(nextDueDate),
      notes: notes,
    );
    await refresh();
  }

  Future<int> importRecords(List<Map<String, Object?>> records) async {
    final count = await database.importRecords(records);
    await refresh();
    return count;
  }

  Future<String> createJsonBackup() async {
    final tables = await database.exportTables();
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'cattle-manager-backup-v1',
      'created_at': DateTime.now().toIso8601String(),
      ...tables,
    });
  }

  Future<void> restoreJsonBackup(String contents) async {
    final decoded = jsonDecode(contents);
    if (decoded is! Map<String, Object?> ||
        decoded['format'] != 'cattle-manager-backup-v1') {
      throw const FormatException('This is not a Cattle Manager JSON backup.');
    }
    await database.restoreTables(decoded);
    await refresh();
  }

  Future<void> loadSampleHerd() async {
    await database.loadSampleHerd();
    await refresh();
  }

  Future<void> clearAllData() async {
    await database.clearAllData();
    await refresh();
  }

  static String isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
