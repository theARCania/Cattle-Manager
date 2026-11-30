import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../utils/date_formatting.dart';

class BulkMilkingScreen extends StatefulWidget {
  const BulkMilkingScreen({this.initialAnimalId, super.key});

  final String? initialAnimalId;

  @override
  State<BulkMilkingScreen> createState() => _BulkMilkingScreenState();
}

class _BulkMilkingScreenState extends State<BulkMilkingScreen> {
  final Map<String, TextEditingController> _am = {};
  final Map<String, TextEditingController> _pm = {};
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    for (final controller in [..._am.values, ..._pm.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    var animals = controller.cattle
        .where(
          (animal) => animal.isActive && animal.lifeStage.startsWith('Milking'),
        )
        .toList();
    if (widget.initialAnimalId != null) {
      animals = animals
          .where((animal) => animal.id == widget.initialAnimalId)
          .toList();
    }
    for (final animal in animals) {
      _am.putIfAbsent(animal.id, TextEditingController.new);
      _pm.putIfAbsent(animal.id, TextEditingController.new);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bulk milk entry')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${animals.length} milking animals',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(displayDate(FarmController.isoDate(_date))),
                ),
              ],
            ),
          ),
          Expanded(
            child: animals.isEmpty
                ? const Center(child: Text('No active milking animals found.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: animals.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final animal = animals[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    child: Text(animal.tagNumber ?? '—'),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      animal.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_total(animal.id).toStringAsFixed(1)} L',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _litersField(
                                      label: 'AM (L)',
                                      controller: _am[animal.id]!,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _litersField(
                                      label: 'PM (L)',
                                      controller: _pm[animal.id]!,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving || animals.isEmpty
                      ? null
                      : () => _save(animals),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving…' : 'Save all'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _litersField({
    required String label,
    required TextEditingController controller,
  }) => TextField(
    controller: controller,
    onChanged: (_) => setState(() {}),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label, suffixText: 'L'),
  );

  double _total(String id) =>
      (double.tryParse(_am[id]?.text ?? '') ?? 0) +
      (double.tryParse(_pm[id]?.text ?? '') ?? 0);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save(List<Cattle> animals) async {
    final entries = <String, ({double am, double pm})>{};
    for (final animal in animals) {
      final amText = _am[animal.id]!.text.trim();
      final pmText = _pm[animal.id]!.text.trim();
      if (amText.isEmpty && pmText.isEmpty) continue;
      final am = double.tryParse(amText.isEmpty ? '0' : amText);
      final pm = double.tryParse(pmText.isEmpty ? '0' : pmText);
      if (am == null || pm == null || am < 0 || pm < 0) {
        _showMessage('Enter valid non-negative liters for ${animal.name}.');
        return;
      }
      entries[animal.id] = (am: am, pm: pm);
    }
    if (entries.isEmpty) {
      _showMessage('Enter at least one AM or PM milk amount.');
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<FarmController>().saveMilking(_date, entries);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _showMessage('Could not save milk records: $error');
      }
    }
  }

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text(
          'Quick farm records',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text('Record routine herd care and daily production.'),
        const SizedBox(height: 18),
        _RecordAction(
          icon: Icons.water_drop_outlined,
          title: 'Bulk milk entry',
          subtitle: 'Log AM and PM yield for milking animals.',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const BulkMilkingScreen()),
          ),
        ),
        const SizedBox(height: 10),
        _RecordAction(
          icon: Icons.medical_services_outlined,
          title: 'Vaccination / deworming',
          subtitle: 'Apply a health record to one or more animals.',
          onTap: () => _addBulkMedical(context),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                'Upcoming and overdue',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Text('${controller.alerts.length}'),
          ],
        ),
        const SizedBox(height: 8),
        if (controller.alerts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No reminders due in the next 30 days.'),
            ),
          )
        else
          ...controller.alerts.map(
            (alert) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(
                  '${alert['alert_type']}  ·  ${alert['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${alert['tag_number'] ?? 'No tag'}'
                  '  ·  ${_alertDate(alert)}',
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _addBulkMedical(BuildContext context) async {
    try {
      final controller = context.read<FarmController>();
      final messenger = ScaffoldMessenger.of(context);
      final saved = await showMedicalRecordDialog(context);
      if (saved && messenger.mounted) {
        await controller.refresh();
        if (messenger.mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Health records saved.')),
          );
        }
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save health records: $error')),
        );
      }
    }
  }
}

String _alertDate(Map<String, Object?> alert) {
  final type = alert['alert_type'];
  final date = switch (type) {
    'Pregnancy check' => alert['pd_check_date'] as String?,
    'Expected calving' => alert['expected_calving_date'] as String?,
    _ => alert['next_due_date'] as String?,
  };
  return displayDate(date);
}

class _RecordAction extends StatelessWidget {
  const _RecordAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: Icon(icon),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
    ),
  );
}

Future<bool> showMedicalRecordDialog(
  BuildContext context, {
  List<String>? animalIds,
}) async {
  final controller = context.read<FarmController>();
  final eligible = controller.cattle
      .where((animal) => animal.isActive)
      .toList();
  final fixedIds = animalIds?.toSet();
  final selected = fixedIds ?? <String>{};
  final titleController = TextEditingController();
  final notesController = TextEditingController();
  var type = 'Vaccination';
  var date = DateTime.now();
  DateTime? nextDue;
  try {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Log health record'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Record type'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Vaccination',
                        child: Text('Vaccination'),
                      ),
                      DropdownMenuItem(
                        value: 'Deworming',
                        child: Text('Deworming'),
                      ),
                      DropdownMenuItem(
                        value: 'Surgery/Injury',
                        child: Text('Surgery / injury'),
                      ),
                      DropdownMenuItem(
                        value: 'Treatment/Illness',
                        child: Text('Treatment / illness'),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => type = value ?? type),
                  ),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Vaccine / treatment title',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _medicalPickDate(
                              context,
                              date,
                            );
                            if (picked != null) {
                              setDialogState(() => date = picked);
                            }
                          },
                          child: Text(
                            'Date: ${displayDate(FarmController.isoDate(date))}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _medicalPickDate(
                              context,
                              nextDue ?? date,
                            );
                            if (picked != null) {
                              setDialogState(() => nextDue = picked);
                            }
                          },
                          child: Text(
                            nextDue == null
                                ? 'Next due date'
                                : 'Due: ${displayDate(FarmController.isoDate(nextDue!))}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: notesController,
                    decoration: const InputDecoration(labelText: 'Notes'),
                    maxLines: 2,
                  ),
                  if (fixedIds == null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Select animals (${selected.length})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    SizedBox(
                      height: 210,
                      child: ListView.builder(
                        itemCount: eligible.length,
                        itemBuilder: (context, index) {
                          final animal = eligible[index];
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: selected.contains(animal.id),
                            title: Text(animal.name),
                            subtitle: Text(animal.tagNumber ?? 'No tag'),
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked == true) {
                                  selected.add(animal.id);
                                } else {
                                  selected.remove(animal.id);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: titleController.text.trim().isEmpty || selected.isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text(
                fixedIds == null
                    ? 'Save for ${selected.length}'
                    : 'Save record',
              ),
            ),
          ],
        ),
      ),
    );
    if (result != true) return false;
    final title = titleController.text.trim();
    if (title.isEmpty) {
      throw const FormatException('Enter the vaccine or treatment name.');
    }
    for (final id in selected) {
      await controller.addMedicalRecord(
        cattleId: id,
        type: type,
        title: title,
        date: date,
        nextDueDate: nextDue,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
      );
    }
    return true;
  } finally {
    titleController.dispose();
    notesController.dispose();
  }
}

Future<DateTime?> _medicalPickDate(BuildContext context, DateTime initial) =>
    showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: DateTime(2101),
    );
