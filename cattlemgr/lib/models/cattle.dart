class Cattle {
  const Cattle({
    required this.id,
    required this.name,
    this.tagNumber,
    this.gender = 'F',
    this.breed = 'Gir',
    this.lifeStage = 'Heifer',
    this.dob,
    this.approxAgeMonths,
    this.birthType,
    this.motherTag,
    this.fatherTagOrBull,
    this.currentLactationNo = 0,
    this.lastLactationDate,
    this.dryDate,
    this.salePriority = 'Normal',
    this.soldDate,
    this.soldNotes,
    this.comments,
    this.latestMilkLiters,
  });

  final String id;
  final String? tagNumber;
  final String name;
  final String gender;
  final String breed;
  final String lifeStage;
  final String? dob;
  final int? approxAgeMonths;
  final String? birthType;
  final String? motherTag;
  final String? fatherTagOrBull;
  final int currentLactationNo;
  final String? lastLactationDate;
  final String? dryDate;
  final String salePriority;
  final String? soldDate;
  final String? soldNotes;
  final String? comments;
  final double? latestMilkLiters;

  bool get isActive => lifeStage != 'Sold' && lifeStage != 'Deceased';

  factory Cattle.fromMap(Map<String, Object?> map) => Cattle(
    id: map['id']! as String,
    tagNumber: map['tag_number'] as String?,
    name: map['name']! as String,
    gender: map['gender'] as String? ?? 'F',
    breed: map['breed'] as String? ?? 'Gir',
    lifeStage: map['life_stage'] as String? ?? 'Heifer',
    dob: map['dob'] as String?,
    approxAgeMonths: (map['approx_age_months'] as num?)?.toInt(),
    birthType: map['birth_type'] as String?,
    motherTag: map['mother_tag'] as String?,
    fatherTagOrBull: map['father_tag_or_bull'] as String?,
    currentLactationNo: (map['current_lactation_no'] as num?)?.toInt() ?? 0,
    lastLactationDate: map['last_lactation_date'] as String?,
    dryDate: map['dry_date'] as String?,
    salePriority: map['sale_priority'] as String? ?? 'Normal',
    soldDate: map['sold_date'] as String?,
    soldNotes: map['sold_notes'] as String?,
    comments: map['comments'] as String?,
    latestMilkLiters:
        (map['latest_milk_liters'] as num?)?.toDouble() ??
        (map['latest_avg_liters'] as num?)?.toDouble(),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'tag_number': tagNumber,
    'name': name.trim(),
    'gender': gender,
    'breed': breed,
    'life_stage': lifeStage,
    'dob': dob,
    'approx_age_months': approxAgeMonths,
    'birth_type': birthType,
    'mother_tag': motherTag,
    'father_tag_or_bull': fatherTagOrBull,
    'current_lactation_no': currentLactationNo,
    'last_lactation_date': lastLactationDate,
    'dry_date': dryDate,
    'sale_priority': salePriority,
    'sold_date': soldDate,
    'sold_notes': soldNotes,
    'comments': comments,
    'latest_avg_liters': latestMilkLiters,
    'updated_at': DateTime.now().toIso8601String(),
  };
}
