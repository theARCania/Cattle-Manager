/// Dates are stored as ISO `yyyy-MM-dd` and shown like the sheet: `dd/MM/yy`.
String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String displayDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final date = DateTime.tryParse(iso);
  if (date == null) return iso;
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${(date.year % 100).toString().padLeft(2, '0')}';
}

/// Reads sheet dates such as `24/11/26`, `4/11/2026`, `21/10/26.` or ISO.
/// Returns ISO `yyyy-MM-dd`, or null when the text is empty or not a date.
String? parseSheetDate(String? raw) {
  final text = (raw ?? '').trim().replaceAll(RegExp(r'[^0-9/\-.]'), '');
  final cleaned = text.replaceAll(RegExp(r'[.\-/]+$'), '');
  if (cleaned.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(cleaned);
  if (iso != null) {
    return _build(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  }
  final parts = cleaned.split(RegExp(r'[/\-.]'));
  if (parts.length != 3) return null;
  final day = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  var year = int.tryParse(parts[2]);
  if (day == null || month == null || year == null) return null;
  if (year < 100) year += 2000;
  return _build(year, month, day);
}

String? _build(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  if (date.month != month) return null;
  return isoDate(date);
}

String addDays(String iso, int days) =>
    isoDate(DateTime.parse(iso).add(Duration(days: days)));

/// Age like "2y 3m" from an ISO date of birth.
String ageLabel(String? dob) {
  final birth = dob == null ? null : DateTime.tryParse(dob);
  if (birth == null) return '';
  final now = DateTime.now();
  var months = (now.year - birth.year) * 12 + now.month - birth.month;
  if (now.day < birth.day) months--;
  if (months < 0) return '';
  if (months < 12) return '${months}m';
  return '${months ~/ 12}y ${months % 12}m';
}
