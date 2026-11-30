import 'package:intl/intl.dart';

final DateFormat _displayDateFormat = DateFormat('dd/MM/yyyy');

String displayDate(String? value) {
  if (value == null || value.isEmpty) return '—';
  final date = DateTime.tryParse(value);
  return date == null ? value : _displayDateFormat.format(date);
}

String ageLabel(String? dob, int? approximateMonths) {
  int? months;
  if (dob != null && dob.isNotEmpty) {
    final birth = DateTime.tryParse(dob);
    if (birth != null) {
      final today = DateTime.now();
      months = (today.year - birth.year) * 12 + today.month - birth.month;
      if (today.day < birth.day) months--;
    }
  }
  months ??= approximateMonths;
  if (months == null || months < 0) return 'Age not recorded';
  return '${months ~/ 12}y ${months % 12}m';
}
