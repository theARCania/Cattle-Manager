import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../utils/date_formatting.dart';

class EditAnimalScreen extends StatefulWidget {
  const EditAnimalScreen({
    this.animal,
    this.motherTag,
    this.fatherTagOrBull,
    this.initialDob,
    this.initialName,
    this.initialTagNumber,
    this.initialGender,
    super.key,
  });

  final Cattle? animal;
  final String? motherTag;
  final String? fatherTagOrBull;
  final DateTime? initialDob;
  final String? initialName;
  final String? initialTagNumber;
  final String? initialGender;

  @override
  State<EditAnimalScreen> createState() => _EditAnimalScreenState();
}

class _EditAnimalScreenState extends State<EditAnimalScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tag;
  late final TextEditingController _name;
  late final TextEditingController _approxAge;
  late final TextEditingController _mother;
  late final TextEditingController _sire;
  late final TextEditingController _lactation;
  late final TextEditingController _comments;
  String _gender = 'F';
  String _breed = 'Gir';
  String _stage = 'Heifer';
  String _priority = 'Normal';
  String? _dob;
  bool _saving = false;

  static const _breeds = ['Gir', 'Suvarna Kapila', 'Cross', 'Other'];
  static const _priorities = ['Normal', 'High Sale Priority', 'Sold'];
  static const _stages = [
    'Milking',
    'Milking-AI',
    'Milking-Pregnant',
    'Dry',
    'Dry-AI',
    'Dry-Pregnant',
    'Heifer',
    'F-Weaner',
    'F-Calf',
    'M-Weaner',
    'M-Calf',
    'Bull',
    'Sold',
    'Deceased',
  ];

  @override
  void initState() {
    super.initState();
    final animal = widget.animal;
    _tag = TextEditingController(
      text: animal?.tagNumber ?? widget.initialTagNumber ?? '',
    );
    _name = TextEditingController(
      text: animal?.name ?? widget.initialName ?? '',
    );
    _approxAge = TextEditingController(
      text: animal?.approxAgeMonths?.toString() ?? '',
    );
    _mother = TextEditingController(
      text: animal?.motherTag ?? widget.motherTag ?? '',
    );
    _sire = TextEditingController(
      text: animal?.fatherTagOrBull ?? widget.fatherTagOrBull ?? '',
    );
    _lactation = TextEditingController(
      text: animal?.currentLactationNo.toString() ?? '0',
    );
    _comments = TextEditingController(text: animal?.comments ?? '');
    final rawGender = animal?.gender ?? widget.initialGender ?? 'F';
    _gender = rawGender == 'M' ? 'M' : 'F';
    _breed = animal?.breed ?? 'Gir';
    _stage = animal?.lifeStage ?? 'Heifer';
    final rawPriority = animal?.salePriority ?? 'Normal';
    _priority = _priorities.contains(rawPriority) ? rawPriority : 'Normal';
    if (_stage == 'Sold') {
      _priority = 'Sold';
    } else if (_priority == 'Sold') {
      _stage = 'Sold';
    }
    _dob =
        animal?.dob ??
        (widget.initialDob == null
            ? null
            : FarmController.isoDate(widget.initialDob!));
  }

  @override
  void dispose() {
    _tag.dispose();
    _name.dispose();
    _approxAge.dispose();
    _mother.dispose();
    _sire.dispose();
    _lactation.dispose();
    _comments.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.animal == null ? 'Add animal' : 'Edit animal'),
    ),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Animal details',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name *'),
            textCapitalization: TextCapitalization.words,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter an animal name.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _tag,
            decoration: const InputDecoration(
              labelText: 'Tag number',
              helperText: 'Leave blank for an untagged calf.',
            ),
            textCapitalization: TextCapitalization.characters,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _gender,
                  decoration: const InputDecoration(labelText: 'Gender'),
                  items: const [
                    DropdownMenuItem(value: 'F', child: Text('Female')),
                    DropdownMenuItem(value: 'M', child: Text('Male')),
                  ],
                  onChanged: (value) => setState(() => _gender = value ?? 'F'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _breed,
                  decoration: const InputDecoration(labelText: 'Breed'),
                  items:
                      (_breeds.contains(_breed)
                              ? _breeds
                              : [..._breeds, _breed])
                          .map(
                            (breed) => DropdownMenuItem(
                              value: breed,
                              child: Text(breed),
                            ),
                          )
                          .toList(),
                  onChanged: (value) => setState(() => _breed = value ?? 'Gir'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('stage-$_stage'),
            initialValue: _stages.contains(_stage) ? _stage : 'Heifer',
            decoration: const InputDecoration(labelText: 'Life stage'),
            items: _stages
                .map(
                  (stage) => DropdownMenuItem(value: stage, child: Text(stage)),
                )
                .toList(),
            onChanged: (value) => setState(() {
              _stage = value ?? 'Heifer';
              if (_stage == 'Sold') {
                _priority = 'Sold';
              } else if (_priority == 'Sold') {
                _priority = 'Normal';
              }
            }),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDob,
            icon: const Icon(Icons.calendar_month),
            label: Text(
              _dob == null
                  ? 'Date of birth'
                  : 'Date of birth: ${displayDate(_dob)}',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _approxAge,
            decoration: const InputDecoration(
              labelText: 'Approximate age (months)',
            ),
            keyboardType: TextInputType.number,
            validator: (value) {
              if (value == null || value.isEmpty) return null;
              final months = int.tryParse(value);
              return months == null || months < 0
                  ? 'Enter a valid age in months.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _mother,
                  decoration: const InputDecoration(
                    labelText: 'Mother tag/name',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _sire,
                  decoration: const InputDecoration(labelText: 'Sire / bull'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _lactation,
            decoration: const InputDecoration(labelText: 'Current lactation #'),
            keyboardType: TextInputType.number,
            validator: (value) {
              final number = int.tryParse(value ?? '');
              return number == null || number < 0
                  ? 'Enter a valid lactation number.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('priority-$_priority'),
            initialValue: _priority,
            decoration: const InputDecoration(labelText: 'Sale priority'),
            items: const [
              DropdownMenuItem(value: 'Normal', child: Text('Normal')),
              DropdownMenuItem(
                value: 'High Sale Priority',
                child: Text('High Sale Priority'),
              ),
              DropdownMenuItem(value: 'Sold', child: Text('Sold')),
            ],
            onChanged: (value) => setState(() {
              _priority = value ?? 'Normal';
              if (_priority == 'Sold') {
                _stage = 'Sold';
              } else if (_stage == 'Sold') {
                _stage = 'Dry';
              }
            }),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _comments,
            decoration: const InputDecoration(labelText: 'Comments'),
            maxLines: 3,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Saving…' : 'Save animal'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    ),
  );

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _dob == null ? now : DateTime.parse(_dob!),
      firstDate: DateTime(1950),
      lastDate: now,
    );
    if (selected != null) {
      setState(() => _dob = FarmController.isoDate(selected));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = context.read<FarmController>();
    final name = _name.text.trim();
    final tag = _tag.text.trim().isEmpty ? null : _tag.text.trim();
    if (tag != null) {
      final normalizedTag = tag.toLowerCase();
      final collision = controller.cattle.any(
        (other) =>
            other.id != widget.animal?.id &&
            (other.tagNumber?.toLowerCase() == normalizedTag ||
                (widget.animal == null && other.id == 'TAG-$tag')),
      );
      if (collision) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tag number "$tag" is already in use.')),
        );
        return;
      }
    }
    setState(() => _saving = true);
    final isSold = _stage == 'Sold';
    final id =
        widget.animal?.id ??
        (tag == null
            ? 'UNTAGGED-${name.toUpperCase()}-${DateTime.now().microsecondsSinceEpoch}'
            : 'TAG-$tag');
    final animal = Cattle(
      id: id,
      name: name,
      tagNumber: tag,
      gender: _gender,
      breed: _breed,
      lifeStage: _stage,
      dob: _dob,
      approxAgeMonths: int.tryParse(_approxAge.text),
      birthType: widget.animal?.birthType,
      motherTag: _mother.text.trim().isEmpty ? null : _mother.text.trim(),
      fatherTagOrBull: _sire.text.trim().isEmpty ? null : _sire.text.trim(),
      currentLactationNo: int.parse(_lactation.text),
      lastLactationDate: widget.animal?.lastLactationDate,
      dryDate: widget.animal?.dryDate,
      salePriority: _priority,
      soldDate: isSold
          ? widget.animal?.soldDate ?? FarmController.isoDate(DateTime.now())
          : null,
      soldNotes: widget.animal?.soldNotes,
      comments: _comments.text.trim().isEmpty ? null : _comments.text.trim(),
    );
    try {
      await controller.saveCattle(animal);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save animal: $error')),
        );
      }
    }
  }
}
