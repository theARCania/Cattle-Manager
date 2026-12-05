/// One line of the cash book: money received or paid on a date.
class CashEntry {
  const CashEntry({
    this.id,
    required this.date,
    this.received = 0,
    this.paid = 0,
    this.particulars = '',
    this.party = '',
  });

  final int? id;
  final String date;
  final double received;
  final double paid;
  final String particulars;

  /// Who the money came from or went to.
  final String party;

  /// For "Search Party/Particulars".
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty || particulars.toLowerCase().contains(q) || party.toLowerCase().contains(q);
  }

  bool get isReceived => received > 0;
  double get amount => isReceived ? received : paid;

  factory CashEntry.fromMap(Map<String, Object?> m) => CashEntry(
    id: (m['id'] as num?)?.toInt(),
    date: m['date']! as String,
    received: (m['received'] as num?)?.toDouble() ?? 0,
    paid: (m['paid'] as num?)?.toDouble() ?? 0,
    particulars: m['particulars'] as String? ?? '',
    party: m['party'] as String? ?? '',
  );
}

/// Indian-style grouping like the sheet: 2123907 -> 21,23,907.
String rupees(double v) {
  final negative = v < 0;
  final whole = v.abs().truncate();
  final paise = ((v.abs() - whole) * 100).round();
  var digits = '$whole';
  var out = '';
  if (digits.length > 3) {
    out = ',${digits.substring(digits.length - 3)}';
    digits = digits.substring(0, digits.length - 3);
    while (digits.length > 2) {
      out = ',${digits.substring(digits.length - 2)}$out';
      digits = digits.substring(0, digits.length - 2);
    }
    out = '$digits$out';
  } else {
    out = digits;
  }
  if (paise > 0) out = '$out.${paise.toString().padLeft(2, '0')}';
  return negative ? '-$out' : out;
}
