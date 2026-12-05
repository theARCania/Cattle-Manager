import '../utils/date_formatting.dart';

/// Morning ÷ evening from the herd's daily totals (e.g. Mon–Sat before a
/// Sunday). Cows usually give more in the morning, so this is above 1.
/// Returns 1 when there is nothing to go on.
double morningRatio(Iterable<({double morning, double evening})> days) {
  var morning = 0.0, evening = 0.0;
  for (final d in days) {
    if (d.morning <= 0 || d.evening <= 0) continue; // a half-filled day would skew it
    morning += d.morning;
    evening += d.evening;
  }
  return evening == 0 ? 1 : morning / evening;
}

/// Moving average of a cow's latest Sunday evenings (newest first).
double? movingAverage(List<double> newestFirst, {int weeks = 4}) {
  final last = newestFirst.where((v) => v > 0).take(weeks).toList();
  if (last.isEmpty) return null;
  return last.reduce((a, b) => a + b) / last.length;
}

/// Total milk of one lactation by the Test Interval Method, from the weekly
/// (Sunday) day totals:
/// * calving → first Sunday: the first Sunday's yield for each day,
/// * between two Sundays: the average of the two for each day,
/// * after the last Sunday: its yield for up to a week (to [asOf] for a cow
///   still milking), or half a week once the lactation is over, since she
///   went dry some time before the next Sunday recording.
({double total, int days})? lactationTotal({
  required String calving,
  required List<({String date, double litres})> tests,
  required bool ongoing,
  String? asOf,
}) {
  final list = tests.where((t) => t.date.compareTo(calving) >= 0).toList()..sort((a, b) => a.date.compareTo(b.date));
  if (list.isEmpty) return null;
  int gap(String a, String b) => DateTime.parse(b).difference(DateTime.parse(a)).inDays;
  var total = list.first.litres * gap(calving, list.first.date);
  for (var i = 1; i < list.length; i++) {
    total += (list[i - 1].litres + list[i].litres) / 2 * gap(list[i - 1].date, list[i].date);
  }
  final last = list.last;
  final double tail = ongoing ? gap(last.date, asOf ?? isoDate(today())).clamp(0, 7).toDouble() : 3.5;
  total += last.litres * tail;
  final days = gap(calving, last.date) + tail.round();
  return (total: total, days: days);
}
