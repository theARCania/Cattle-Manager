import 'package:csv/csv.dart';
import 'package:intl/intl.dart';

class CattleCsv {
  static List<Map<String, Object?>> parse(String contents) {
    final rows = csv.decode(contents.replaceFirst('\uFEFF', ''));
    if (rows.isEmpty) return [];

    final headers = rows.first
        .map((value) => value.toString().trim().toLowerCase())
        .toList();
    final records = <Map<String, Object?>>[];
    for (final row in rows.skip(1)) {
      if (row.every((value) => value.toString().trim().isEmpty)) continue;
      final values = <String, String>{};
      for (var index = 0; index < headers.length; index++) {
        values[headers[index]] = index < row.length
            ? row[index].toString().trim()
            : '';
      }

      final name = _value(values, 'name');
      if (name.isEmpty) continue;
      final tag = _nullable(values['tag_number']);
      final explicitId = _value(values, 'cattle_id').isNotEmpty
          ? _value(values, 'cattle_id')
          : _value(values, 'id');
      final id = explicitId.isNotEmpty
          ? explicitId
          : tag == null
          ? 'UNTAGGED-${name.toUpperCase()}'
          : 'TAG-$tag';

      final avgLitersText = _value(values, 'latest_total_avg_liters').isNotEmpty
          ? _value(values, 'latest_total_avg_liters')
          : _value(values, 'latest_avg_liters');

      records.add({
        'id': id,
        'tag_number': tag,
        'name': name,
        'gender': _value(values, 'gender').isEmpty
            ? 'F'
            : _value(values, 'gender'),
        'breed': _value(values, 'breed').isEmpty
            ? 'Gir'
            : _value(values, 'breed'),
        'life_stage': _value(values, 'life_stage').isEmpty
            ? 'Heifer'
            : _value(values, 'life_stage'),
        'dob': _date(values['dob']),
        'approx_age_months': int.tryParse(_value(values, 'approx_age_months')),
        'birth_type': _nullable(values['birth_type']),
        'mother_tag': _nullable(values['mother_tag']),
        'father_tag_or_bull': _nullable(values['father_tag_or_bull']),
        'current_lactation_no':
            int.tryParse(_value(values, 'current_lactation_no')) ?? 0,
        'last_lactation_date': _date(values['last_lactation_date']),
        'dry_date': _date(values['dry_date']),
        'sale_priority': _value(values, 'sale_priority').isEmpty
            ? 'Normal'
            : _value(values, 'sale_priority'),
        'sold_date': _date(values['sold_date']),
        'sold_notes': _nullable(values['sold_notes']),
        'comments': _nullable(values['comments']),
        'ai_date': _date(values['ai_date']),
        'bull_or_ai_code': _nullable(values['bull_or_ai_code']),
        'pd_check_date': _date(values['pd_check_date']),
        'check_result': _nullable(values['check_result']),
        'expected_calving_date': _date(values['expected_calving_date']),
        'latest_avg_liters': double.tryParse(avgLitersText),
      });
    }
    return records;
  }

  static String? _date(String? value) {
    final input = value?.trim() ?? '';
    if (input.isEmpty) return null;
    final iso = DateTime.tryParse(input);
    if (iso != null) return DateFormat('yyyy-MM-dd').format(iso);

    for (final format in ['d/M/yyyy', 'd/M/yy', 'd-M-yyyy', 'd-M-yy']) {
      try {
        return DateFormat('yyyy-MM-dd')
            .format(DateFormat(format).parseStrict(input));
      } on FormatException {
        continue;
      }
    }
    throw FormatException('Invalid date "$input". Use ISO or DD/MM/YYYY.');
  }

  static String _value(Map<String, String> values, String key) =>
      values[key]?.trim() ?? '';

  static String? _nullable(String? value) {
    final result = value?.trim() ?? '';
    return result.isEmpty ? null : result;
  }
}
