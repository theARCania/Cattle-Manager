import 'package:flutter/material.dart';

/// One stage from the farm sheet's Stage dropdown.
class Stage {
  const Stage(this.short, this.meaning, this.background, this.foreground);

  final String short;
  final String meaning;
  final Color background;
  final Color foreground;
}

const milking = 'Milking';
const milkPr = 'Milk-Pr';
const milkAi = 'Milk-Ai';
const dry = 'Dry';
const dryPr = 'Dry-Pr';
const dryAi = 'Dry-Ai';
const heifer = 'Heifer';
const fWnr = 'F-Wnr';
const fCalf = 'F-Calf';
const mWnr = 'M-Wnr';
const mCalf = 'M-Calf';
const bull = 'Bull';

/// Same order and colours as the sheet's dropdown.
const List<Stage> stages = [
  Stage(milking, 'Milking', Color(0xFFC8E6C9), Color(0xFF1B6B2F)),
  Stage(dry, 'Dry', Color(0xFFF6C9C4), Color(0xFFB3261E)),
  Stage(milkPr, 'Milking & pregnant', Color(0xFFF8C9A6), Color(0xFF7A3E00)),
  Stage(milkAi, 'Milking & AI done', Color(0xFFFFE49A), Color(0xFF6B5300)),
  Stage(dryAi, 'Dry & AI done', Color(0xFFE2CCF0), Color(0xFF6A3C8C)),
  Stage(dryPr, 'Dry & pregnant', Color(0xFFBEE3F2), Color(0xFF0B5394)),
  Stage(heifer, 'Heifer', Color(0xFFC9DFE0), Color(0xFF2F4F4F)),
  Stage(fWnr, 'Female weaner', Color(0xFF5B3F86), Colors.white),
  Stage(mWnr, 'Male weaner', Color(0xFF3C4740), Colors.white),
  Stage(fCalf, 'Female calf', Color(0xFF7A4A12), Colors.white),
  Stage(mCalf, 'Male calf', Color(0xFFB71C1C), Colors.white),
  Stage(bull, 'Bull', Color(0xFF4A4128), Colors.white),
];

Stage stageInfo(String short) => stages.firstWhere(
  (stage) => stage.short == short,
  orElse: () => Stage(short, short, const Color(0xFFE0E0E0), Colors.black87),
);

const milkingStages = {milking, milkPr, milkAi};
const dryStages = {dry, dryPr, dryAi};
const aiStages = {milkAi, dryAi};
const pregnantStages = {milkPr, dryPr};
const maleStages = {mWnr, mCalf, bull};

/// Accepts sheet spellings like "milk-ai", "Dry-PR" or "Milking-Pregnant".
String? normaliseStage(String? raw) {
  final value = (raw ?? '').trim().toLowerCase().replaceAll(' ', '');
  if (value.isEmpty) return null;
  for (final stage in stages) {
    if (stage.short.toLowerCase() == value) return stage.short;
  }
  const aliases = {
    'milking-pregnant': milkPr,
    'milking-ai': milkAi,
    'dry-pregnant': dryPr,
    'dry-ai': dryAi,
    'f-weaner': fWnr,
    'm-weaner': mWnr,
    'heifers': heifer,
    'bulls': bull,
  };
  return aliases[value];
}

/// One row of the home "Total Cattle Count" table.
class CountRow {
  const CountRow(this.label, this.stages, {this.total = false, this.warn = false});

  final String label;
  final Set<String> stages;
  final bool total;
  final bool warn;
}

final List<CountRow> countRows = [
  const CountRow('Milking', milkingStages),
  const CountRow('Dry', dryStages),
  CountRow('Cows', {...milkingStages, ...dryStages}, total: true),
  const CountRow('Milking & Pregnant', {milkPr}),
  const CountRow('Dry & Pregnant', {dryPr}),
  const CountRow('Pregnant', pregnantStages, total: true),
  const CountRow('Milking & AI', {milkAi}),
  const CountRow('Dry & AI', {dryAi}),
  const CountRow('Dry', {dry}, warn: true),
  const CountRow('AI', aiStages, total: true),
  const CountRow('Heifers', {heifer}),
  const CountRow('F - Weaners', {fWnr}),
  const CountRow('F - Calves', {fCalf}),
  const CountRow('M - Weaners', {mWnr}),
  const CountRow('M - Calves', {mCalf}),
  const CountRow('Bulls', {bull}),
  CountRow('Total', stages.map((s) => s.short).toSet(), total: true),
];

/// Optional wards an animal can be put in (stored short, shown with "Ward").
class Ward {
  const Ward(this.key, this.label, this.color);

  final String key;
  final String label;
  final Color color;
}

const List<Ward> wards = [
  Ward('ICU', 'ICU Ward', Color(0xFFC62828)),
  Ward('Pregnancy', 'Pregnancy Ward', Color(0xFF0B5394)),
  Ward('Delivery', 'Delivery Ward', Color(0xFF7A3E00)),
];

Ward? wardInfo(String? key) {
  for (final w in wards) {
    if (w.key == key) return w;
  }
  return null;
}

/// Groups offered when adding a vaccination/deworming to many animals at once.
final Map<String, Set<String>> eventGroups = {
  'All Cattle': stages.map((s) => s.short).toSet(),
  'All Cows': {...milkingStages, ...dryStages},
  'Milking Cows': milkingStages,
  'Dry Cows': dryStages,
  'Heifers': {heifer},
  'All Weaners': {fWnr, mWnr},
  'All Calves': {fCalf, mCalf},
  'Bulls': {bull},
};
