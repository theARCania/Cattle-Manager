import 'stages.dart';
import 'stages.dart' as st;

class Cattle {
  const Cattle({
    this.id,
    this.name = '',
    this.tag,
    this.stage = heifer,
    this.dob,
    this.mother,
    this.father,
    this.lactNo,
    this.lactDate,
    this.aiDate,
    this.checkDate,
    this.dueDate,
    this.bull,
    this.comments,
    this.soldDate,
    this.soldNote,
    this.sortOrder = 0,
  });

  final int? id;
  final String name;
  final String? tag;
  final String stage;
  final String? dob;
  final String? mother;
  final String? father;
  final int? lactNo;
  final String? lactDate;
  final String? aiDate;
  final String? checkDate;
  final String? dueDate;

  /// The "Ai/Bull" column: bull or semen used for the current AI.
  final String? bull;
  final String? comments;
  final String? soldDate;
  final String? soldNote;
  final int sortOrder;

  bool get isSold => soldDate != null;
  bool get isMale => maleStages.contains(stage);
  bool get isMilking => milkingStages.contains(stage);
  bool get isCow => milkingStages.contains(stage) || dryStages.contains(stage);
  String get displayName => name.trim().isEmpty ? 'No name' : name.trim();

  String get sellLabel {
    if (stage == st.bull) return 'Sell Bull';
    if ({fCalf, mCalf, fWnr, mWnr}.contains(stage)) return 'Sell Calf';
    return 'Sell Cow';
  }

  factory Cattle.fromMap(Map<String, Object?> map) => Cattle(
    id: (map['id'] as num?)?.toInt(),
    name: map['name'] as String? ?? '',
    tag: map['tag'] as String?,
    stage: map['stage'] as String? ?? heifer,
    dob: map['dob'] as String?,
    mother: map['mother'] as String?,
    father: map['father'] as String?,
    lactNo: (map['lact_no'] as num?)?.toInt(),
    lactDate: map['lact_date'] as String?,
    aiDate: map['ai_date'] as String?,
    checkDate: map['check_date'] as String?,
    dueDate: map['due_date'] as String?,
    bull: map['bull'] as String?,
    comments: map['comments'] as String?,
    soldDate: map['sold_date'] as String?,
    soldNote: map['sold_note'] as String?,
    sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name.trim(),
    'tag': _clean(tag),
    'stage': stage,
    'dob': dob,
    'mother': _clean(mother),
    'father': _clean(father),
    'lact_no': lactNo,
    'lact_date': lactDate,
    'ai_date': aiDate,
    'check_date': checkDate,
    'due_date': dueDate,
    'bull': _clean(bull),
    'comments': _clean(comments),
    'sold_date': soldDate,
    'sold_note': _clean(soldNote),
    'sort_order': sortOrder,
  };

  static String? _clean(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
