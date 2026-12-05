import 'package:csv/csv.dart';

import '../models/cash.dart';
import '../utils/date_formatting.dart';

/// Reads and writes the farm's Cash sheet layout: Date, Received, Paid, Particulars, Party.
class CashCsv {
  static String _key(Object? v) => v.toString().toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

  static double _amount(Object? v) => double.tryParse(v.toString().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;

  /// Rows above the "Date" header (like the sheet's "Bal:" line) are skipped,
  /// as are rows without a date or without any amount.
  static List<CashEntry> parse(String contents) {
    final rows = csv.decode(contents.replaceFirst('﻿', ''));
    final headerAt = rows.indexWhere((r) => r.any((c) => _key(c) == 'date'));
    if (headerAt < 0) throw const FormatException('No "Date" column found.');
    final header = rows[headerAt].map(_key).toList();
    int col(String name) => header.indexWhere((h) => h.startsWith(name));
    final date = col('date'),
        received = col('received'),
        paid = col('paid'),
        particulars = col('particular'),
        party = col('party');
    if (received < 0 && paid < 0) throw const FormatException('No "Received" or "Paid" column found.');
    String cell(List<dynamic> r, int i) => i < 0 || i >= r.length ? '' : '${r[i]}'.trim();

    final out = <CashEntry>[];
    for (final r in rows.skip(headerAt + 1)) {
      final d = parseSheetDate(cell(r, date));
      final rec = _amount(cell(r, received));
      final pay = _amount(cell(r, paid));
      if (d == null || (rec == 0 && pay == 0)) continue;
      out.add(CashEntry(date: d, received: rec, paid: pay, particulars: cell(r, particulars), party: cell(r, party)));
    }
    return out;
  }

  /// Oldest first, like the sheet, with the balance line on top.
  static String export(List<CashEntry> entries) {
    final received = entries.fold<double>(0, (t, e) => t + e.received);
    final paid = entries.fold<double>(0, (t, e) => t + e.paid);
    String n(double v) => v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2));
    return csv.encode([
      ['Bal: ${n(received - paid)}', n(received), n(paid), '', ''],
      ['Date', 'Received', 'Paid', 'Particulars', 'Party'],
      for (final e in entries.reversed) [displayDateLong(e.date), n(e.received), n(e.paid), e.particulars, e.party],
    ]);
  }
}

/// dd/MM/yyyy, as the Cash sheet writes dates.
String displayDateLong(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
