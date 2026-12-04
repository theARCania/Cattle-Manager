import 'package:flutter/material.dart';

import '../models/stages.dart';
import '../utils/date_formatting.dart';

/// Coloured pill showing the stage short form, like the sheet's dropdown.
class StageChip extends StatelessWidget {
  const StageChip(this.stage, {super.key, this.large = false});

  final String stage;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final info = stageInfo(stage);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 10, vertical: large ? 6 : 3),
      decoration: BoxDecoration(color: info.background, borderRadius: BorderRadius.circular(20)),
      child: Text(
        info.short,
        style: TextStyle(color: info.foreground, fontSize: large ? 18 : 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}

Future<DateTime?> pickDate(BuildContext context, DateTime initial) => showDatePicker(
  context: context,
  initialDate: initial,
  firstDate: DateTime(2000),
  lastDate: DateTime(2100),
);

/// Bottom sheet listing all stages; returns the chosen short form.
Future<String?> pickStage(BuildContext context, {String? current}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        for (final s in stages)
          ListTile(
            leading: StageChip(s.short),
            title: Text(s.meaning, style: const TextStyle(fontSize: 17)),
            trailing: s.short == current ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, s.short),
          ),
      ],
    ),
  ),
);

/// Tappable form row showing a date, with a clear button.
class DateField extends StatelessWidget {
  const DateField({required this.label, required this.value, required this.onChanged, super.key});

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final picked = await pickDate(context, DateTime.tryParse(value ?? '') ?? today());
      if (picked != null) onChanged(isoDate(picked));
    },
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: value == null
            ? const Icon(Icons.calendar_today)
            : IconButton(icon: const Icon(Icons.clear), onPressed: () => onChanged(null)),
      ),
      child: Text(displayDate(value), style: const TextStyle(fontSize: 17)),
    ),
  );
}

void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
