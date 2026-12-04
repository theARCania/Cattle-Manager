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

Future<DateTime?> pickDate(BuildContext context, DateTime initial) =>
    showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100));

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

/// Small coloured tag showing which ward an animal is in.
class WardChip extends StatelessWidget {
  const WardChip(this.ward, {super.key});

  final String ward;

  @override
  Widget build(BuildContext context) {
    final info = wardInfo(ward);
    final color = info?.color ?? Colors.black54;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        info?.label ?? ward,
        style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Bottom sheet to put an animal in a ward. Returns '' for "No ward",
/// null when dismissed.
Future<String?> pickWard(BuildContext context, {String? current}) => showModalBottomSheet<String>(
  context: context,
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final w in wards)
          ListTile(
            leading: Icon(Icons.local_hospital, color: w.color),
            title: Text(w.label, style: const TextStyle(fontSize: 18)),
            trailing: w.key == current ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, w.key),
          ),
        ListTile(
          leading: const Icon(Icons.close),
          title: const Text('No ward', style: TextStyle(fontSize: 18)),
          trailing: current == null ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, ''),
        ),
      ],
    ),
  ),
);

/// Text field that suggests matching names as you type (Mother, Father, Bull).
class SuggestField extends StatefulWidget {
  const SuggestField({required this.controller, required this.label, required this.options, super.key});

  final TextEditingController controller;
  final String label;
  final List<String> options;

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawAutocomplete<String>(
    textEditingController: widget.controller,
    focusNode: _focus,
    optionsBuilder: (value) {
      final q = value.text.trim().toLowerCase();
      if (q.isEmpty) return const [];
      final starts = widget.options.where((o) => o.toLowerCase().startsWith(q));
      final contains = widget.options.where((o) => !o.toLowerCase().startsWith(q) && o.toLowerCase().contains(q));
      return [...starts, ...contains].where((o) => o.toLowerCase() != q).take(8);
    },
    fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
      controller: controller,
      focusNode: focus,
      decoration: InputDecoration(labelText: widget.label),
      onSubmitted: (_) => onSubmit(),
    ),
    optionsViewBuilder: (context, onSelected, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260, maxWidth: 360),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final o in options)
                ListTile(
                  title: Text(o, style: const TextStyle(fontSize: 17)),
                  onTap: () => onSelected(o),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
