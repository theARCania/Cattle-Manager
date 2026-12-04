import 'package:csv/csv.dart';

import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';

/// One parsed row of the farm sheet.
class SheetRow {
  const SheetRow(this.cattle, {this.vax, this.vaxDate});

  final Cattle cattle;
  final String? vax;
  final String? vaxDate;
}

/// Reads and writes the farm's Google Sheet layout:
/// Name, Tag, Stage, AI Date, Check, Due Date, Ai/Bull, D.O.B, Mother,
/// Father, Lact., Lact. Date (+ optional Vax, Vax Date, Comments).
class CattleCsv {
  static const exportHeaders = [
    'Name',
    'Tag',
    'Stage',
    'AI Date',
    'Check',
    'Due Date',
    'Ai/Bull',
    'D.O.B',
    'Mother',
    'Father',
    'Lact.',
    'Lact. Date',
    'Comments',
  ];

  static String _key(Object? header) =>
      header.toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static List<SheetRow> parse(String contents) {
    final rows = csv.decode(contents.replaceFirst('﻿', ''));
    if (rows.isEmpty) return [];
    final headers = rows.first.map(_key).toList();
    final result = <SheetRow>[];
    var order = 0;
    for (final row in rows.skip(1)) {
      String? cell(String key) {
        final index = headers.indexOf(key);
        if (index < 0 || index >= row.length) return null;
        final text = row[index].toString().trim().replaceAll(RegExp(r'\s+'), ' ');
        return text.isEmpty ? null : text;
      }

      final stage = normaliseStage(cell('stage'));
      final name = cell('name') ?? '';
      if (stage == null) {
        if (name.isEmpty) continue;
        throw FormatException('"$name" has an unknown stage "${cell('stage')}".');
      }
      final aiDate = parseSheetDate(cell('aidate'));
      result.add(
        SheetRow(
          Cattle(
            name: name,
            tag: cell('tag'),
            stage: stage,
            aiDate: aiDate,
            checkDate:
                parseSheetDate(cell('check')) ??
                (aiDate == null ? null : addDays(aiDate, 75)),
            dueDate: parseSheetDate(cell('duedate')),
            bull: cell('aibull'),
            dob: parseSheetDate(cell('dob')),
            mother: cell('mother'),
            father: cell('father'),
            lactNo: int.tryParse(cell('lact') ?? ''),
            lactDate: parseSheetDate(cell('lactdate')),
            comments: cell('comments'),
            sortOrder: order++,
          ),
          vax: cell('vax'),
          vaxDate: parseSheetDate(cell('vaxdate')),
        ),
      );
    }
    return result;
  }

  static String export(List<Cattle> herd) => csv.encode([
    exportHeaders,
    for (final c in herd)
      [
        c.name,
        c.tag ?? '',
        c.stage,
        displayDate(c.aiDate),
        displayDate(c.checkDate),
        displayDate(c.dueDate),
        c.bull ?? '',
        displayDate(c.dob),
        c.mother ?? '',
        c.father ?? '',
        c.lactNo?.toString() ?? '',
        displayDate(c.lactDate),
        c.comments ?? '',
      ],
  ]);
}
