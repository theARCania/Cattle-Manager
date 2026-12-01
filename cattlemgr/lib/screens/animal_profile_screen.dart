import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../utils/date_formatting.dart';
import 'edit_animal_screen.dart';
import 'workflow_screens.dart';

class AnimalProfileScreen extends StatefulWidget {
  const AnimalProfileScreen({required this.animal, super.key});

  final Cattle animal;

  @override
  State<AnimalProfileScreen> createState() => _AnimalProfileScreenState();
}

class _ProfileBadge extends StatelessWidget {
  const _ProfileBadge({required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) {
    final color = stage.contains('Pregnant') || stage == 'Pregnant'
        ? const Color(0xFFFFF0D8)
        : stage.contains('AI')
        ? const Color(0xFFE7EEF8)
        : const Color(0xFFE7F1E9);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        stage,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _AnimalProfileScreenState extends State<AnimalProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    final matches = controller.cattle.where(
      (item) => item.id == widget.animal.id,
    );
    final animal = matches.isEmpty ? widget.animal : matches.first;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            animal.name,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Edit animal',
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EditAnimalScreen(animal: animal),
                  ),
                );
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            _ProfileHeader(animal: animal, onLineageTap: _openLineage),
            const TabBar(
              tabs: [
                Tab(text: 'Breeding'),
                Tab(text: 'Milking'),
                Tab(text: 'Medical'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _BreedingTab(animal: animal),
                  _MilkingTab(animal: animal),
                  _MedicalTab(animal: animal),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openLineage(String? key) {
    if (key == null || key.isEmpty) return;
    final controller = context.read<FarmController>();
    final matches = controller.cattle.where(
      (animal) =>
          animal.tagNumber?.toLowerCase() == key.toLowerCase() ||
          animal.name.toLowerCase() == key.toLowerCase(),
    );
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No animal record found for "$key".')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimalProfileScreen(animal: matches.first),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.animal, required this.onLineageTap});

  final Cattle animal;
  final ValueChanged<String?> onLineageTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Text(
                  animal.tagNumber ?? '—',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      animal.name,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${animal.breed}  ·  ${animal.gender == 'F' ? 'Female' : 'Male'}',
                    ),
                  ],
                ),
              ),
              _ProfileBadge(stage: animal.lifeStage),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _InfoLine(
                label: 'Age',
                value: ageLabel(animal.dob, animal.approxAgeMonths),
              ),
              _InfoLine(
                label: 'Lactation',
                value: '${animal.currentLactationNo}',
              ),
              _InfoLine(
                label: 'Sale priority',
                value: animal.salePriority == 'Normal'
                    ? 'Normal'
                    : animal.salePriority,
              ),
              _LineageLink(
                label: 'Mother',
                value: animal.motherTag,
                onTap: onLineageTap,
              ),
              _LineageLink(
                label: 'Sire / bull',
                value: animal.fatherTagOrBull,
                onTap: onLineageTap,
              ),
            ],
          ),
          if (animal.comments != null && animal.comments!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              animal.comments!,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ],
      ),
    ),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );
}

class _LineageLink extends StatelessWidget {
  const _LineageLink({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: value == null ? null : () => onTap(value),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.black54),
        ),
        Text(
          value ?? 'Not recorded',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: value == null
                ? Colors.black87
                : Theme.of(context).colorScheme.primary,
            decoration: value == null ? null : TextDecoration.underline,
          ),
        ),
      ],
    ),
  );
}

class _BreedingTab extends StatefulWidget {
  const _BreedingTab({required this.animal});

  final Cattle animal;

  @override
  State<_BreedingTab> createState() => _BreedingTabState();
}

class _BreedingTabState extends State<_BreedingTab> {
  late Future<List<Map<String, Object?>>> _records;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _records = context.read<FarmController>().database.getBreedingRecords(
      widget.animal.id,
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Breeding timeline',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: _logAi,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Log AI'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      FutureBuilder<List<Map<String, Object?>>>(
        future: _records,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(message: snapshot.error.toString());
          }
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.data!.isEmpty) {
            return const _EmptySection(message: 'No breeding records yet.');
          }
          return Column(children: snapshot.data!.map(_buildRecord).toList());
        },
      ),
    ],
  );

  Widget _buildRecord(Map<String, Object?> record) {
    final aiDate = record['ai_date'] as String;
    final result = record['check_result'] as String? ?? 'Pending';
    final recordId = record['id']! as int;
    final canCalve =
        result == 'Pregnant' && record['actual_calving_date'] == null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: Color(0xFF245B43)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI  ·  ${displayDate(aiDate)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                _ProfileBadge(stage: result),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Bull / AI code: ${record['bull_or_ai_code'] ?? 'Not recorded'}',
            ),
            Text(
              'PD check: ${displayDate(record['pd_check_date'] as String?)}',
            ),
            if (result == 'Pregnant')
              Text(
                'Expected calving: ${displayDate(record['expected_calving_date'] as String?)}',
              ),
            if (record['actual_calving_date'] != null)
              Text(
                'Calved: ${displayDate(record['actual_calving_date'] as String?)}'
                '${record['calf_name'] == null ? '' : '  ·  ${record['calf_name']}'}',
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                if (result == 'Pending')
                  OutlinedButton(
                    onPressed: () => _recordPd(recordId, aiDate),
                    child: const Text('Record PD result'),
                  ),
                if (canCalve)
                  FilledButton.tonal(
                    onPressed: () => _recordCalving(record),
                    child: const Text('Record calving'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logAi() async {
    final result = await showDialog<_AiInput>(
      context: context,
      builder: (_) => const _AiDialog(),
    );
    if (result == null || !mounted) return;
    try {
      await context.read<FarmController>().logAi(
        cattleId: widget.animal.id,
        aiDate: result.date,
        bull: result.bull,
      );
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('AI record saved; PD check suggested in 65 days.'),
        ),
      );
    } catch (error) {
      if (mounted) _showError('Could not save AI record: $error');
    }
  }

  Future<void> _recordPd(int recordId, String aiDate) async {
    final result = await showDialog<_PdInput>(
      context: context,
      builder: (_) => _PdDialog(aiDate: DateTime.parse(aiDate)),
    );
    if (result == null || !mounted) return;
    try {
      await context.read<FarmController>().logPdResult(
        recordId,
        result.result,
        DateTime.parse(aiDate),
        expectedCalvingDate: result.expectedDate,
      );
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) _showError('Could not update pregnancy check: $error');
    }
  }

  Future<void> _recordCalving(Map<String, Object?> record) async {
    final input = await showDialog<_CalvingInput>(
      context: context,
      builder: (_) => const _CalvingDialog(),
    );
    if (input == null || !mounted) return;
    try {
      await context.read<FarmController>().logCalving(
        recordId: record['id']! as int,
        date: input.date,
        calfGender: input.gender,
        calfName: input.name,
        calfTag: input.tag,
        comments: input.comments,
      );
      if (!mounted) return;
      setState(_reload);
      final isTwins = input.gender == 'Twins';
      final createCalf = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            isTwins ? 'Create twin calf records?' : 'Create calf record?',
          ),
          content: Text(
            isTwins
                ? 'The cow is now marked as milking. Add the newborn twins to the herd?'
                : 'The cow is now marked as milking. Add the newborn to the herd?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(isTwins ? 'Add first calf' : 'Add calf'),
            ),
          ],
        ),
      );
      if (createCalf == true && mounted) {
        final mother = widget.animal.tagNumber ?? widget.animal.name;
        final sire = record['bull_or_ai_code'] as String?;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EditAnimalScreen(
              motherTag: mother,
              fatherTagOrBull: sire,
              initialDob: input.date,
              initialName: input.name,
              initialTagNumber: input.tag,
              initialGender: input.gender == 'M' ? 'M' : 'F',
            ),
          ),
        );
        if (isTwins && mounted) {
          final addSecond = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Add second twin calf?'),
              content: const Text(
                'Would you like to add the second calf from this calving?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Later'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Add second calf'),
                ),
              ],
            ),
          );
          if (addSecond == true && mounted) {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EditAnimalScreen(
                  motherTag: mother,
                  fatherTagOrBull: sire,
                  initialDob: input.date,
                ),
              ),
            );
          }
        }
        if (mounted) setState(_reload);
      }
    } catch (error) {
      if (mounted) _showError('Could not save calving record: $error');
    }
  }

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class _AiInput {
  const _AiInput(this.date, this.bull);
  final DateTime date;
  final String bull;
}

class _AiDialog extends StatefulWidget {
  const _AiDialog();

  @override
  State<_AiDialog> createState() => _AiDialogState();
}

class _AiDialogState extends State<_AiDialog> {
  final _bull = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _bull.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Log insemination'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _bull,
          decoration: const InputDecoration(labelText: 'Bull / AI code'),
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await _pickDate(context, _date);
            if (picked != null) setState(() => _date = picked);
          },
          icon: const Icon(Icons.calendar_today),
          label: Text('AI date: ${displayDate(FarmController.isoDate(_date))}'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _bull.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _AiInput(_date, _bull.text.trim())),
        child: const Text('Save AI'),
      ),
    ],
  );
}

class _PdInput {
  const _PdInput(this.result, this.expectedDate);
  final String result;
  final DateTime? expectedDate;
}

class _PdDialog extends StatefulWidget {
  const _PdDialog({required this.aiDate});

  final DateTime aiDate;

  @override
  State<_PdDialog> createState() => _PdDialogState();
}

class _PdDialogState extends State<_PdDialog> {
  String _result = 'Pregnant';
  late DateTime _expected = widget.aiDate.add(const Duration(days: 283));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Pregnancy diagnosis'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _result,
          decoration: const InputDecoration(labelText: 'Result'),
          items: const [
            DropdownMenuItem(value: 'Pregnant', child: Text('Pregnant')),
            DropdownMenuItem(
              value: 'Not Pregnant / Repeat',
              child: Text('Not pregnant / repeat'),
            ),
          ],
          onChanged: (value) => setState(() => _result = value ?? 'Pregnant'),
        ),
        if (_result == 'Pregnant') ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await _pickDate(context, _expected);
              if (picked != null) setState(() => _expected = picked);
            },
            icon: const Icon(Icons.event),
            label: Text(
              'Expected calving: ${displayDate(FarmController.isoDate(_expected))}',
            ),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _PdInput(_result, _result == 'Pregnant' ? _expected : null),
        ),
        child: const Text('Save result'),
      ),
    ],
  );
}

class _CalvingInput {
  const _CalvingInput({
    required this.date,
    this.gender,
    this.name,
    this.tag,
    this.comments,
  });

  final DateTime date;
  final String? gender;
  final String? name;
  final String? tag;
  final String? comments;
}

class _CalvingDialog extends StatefulWidget {
  const _CalvingDialog();

  @override
  State<_CalvingDialog> createState() => _CalvingDialogState();
}

class _CalvingDialogState extends State<_CalvingDialog> {
  final _name = TextEditingController();
  final _tag = TextEditingController();
  final _comments = TextEditingController();
  DateTime _date = DateTime.now();
  String? _gender = 'F';

  @override
  void dispose() {
    _name.dispose();
    _tag.dispose();
    _comments.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Record calving'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await _pickDate(context, _date);
              if (picked != null) setState(() => _date = picked);
            },
            icon: const Icon(Icons.calendar_today),
            label: Text(
              'Calving date: ${displayDate(FarmController.isoDate(_date))}',
            ),
          ),
          DropdownButtonFormField<String>(
            initialValue: _gender,
            decoration: const InputDecoration(labelText: 'Calf gender'),
            items: const [
              DropdownMenuItem(value: 'F', child: Text('Female')),
              DropdownMenuItem(value: 'M', child: Text('Male')),
              DropdownMenuItem(value: 'Twins', child: Text('Twins')),
            ],
            onChanged: (value) => setState(() => _gender = value),
          ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Calf name'),
          ),
          TextField(
            controller: _tag,
            decoration: const InputDecoration(labelText: 'Calf tag'),
          ),
          TextField(
            controller: _comments,
            decoration: const InputDecoration(labelText: 'Delivery comments'),
            maxLines: 2,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _CalvingInput(
            date: _date,
            gender: _gender,
            name: _name.text.trim().isEmpty ? null : _name.text.trim(),
            tag: _tag.text.trim().isEmpty ? null : _tag.text.trim(),
            comments: _comments.text.trim().isEmpty
                ? null
                : _comments.text.trim(),
          ),
        ),
        child: const Text('Save calving'),
      ),
    ],
  );
}

class _MilkingTab extends StatefulWidget {
  const _MilkingTab({required this.animal});

  final Cattle animal;

  @override
  State<_MilkingTab> createState() => _MilkingTabState();
}

class _MilkingTabState extends State<_MilkingTab> {
  late Future<List<Map<String, Object?>>> _logs;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _logs = context.read<FarmController>().database.getMilkingLogs(
      widget.animal.id,
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, Object?>>>(
    future: _logs,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _LoadError(message: snapshot.error.toString());
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final logs = snapshot.data!;
      final recent = logs.take(7).toList();
      final average7 = recent.isEmpty
          ? 0.0
          : recent.fold<double>(
                  0,
                  (sum, log) => sum + (log['total_liters'] as num).toDouble(),
                ) /
                recent.length;
      final average30 = logs.isEmpty
          ? 0.0
          : logs
                    .take(30)
                    .fold<double>(
                      0,
                      (sum, log) =>
                          sum + (log['total_liters'] as num).toDouble(),
                    ) /
                math.min(logs.length, 30);
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Milk production',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _logMilk,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Log milk'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _AverageCard(label: '7-day average', value: average7),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _AverageCard(label: '30-day average', value: average30),
              ),
            ],
          ),
          if (recent.length > 1) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  height: 110,
                  child: CustomPaint(
                    painter: _MilkTrendPainter(
                      recent.reversed
                          .map((log) => (log['total_liters'] as num).toDouble())
                          .toList(),
                      Theme.of(context).colorScheme.primary,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (logs.isEmpty)
            const _EmptySection(message: 'No daily milk records yet.')
          else
            ...logs.map(
              (log) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.water_drop_outlined),
                  ),
                  title: Text(
                    '${(log['total_liters'] as num).toStringAsFixed(1)} L',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    'AM ${(log['am_liters'] as num).toStringAsFixed(1)} L'
                    '  ·  PM ${(log['pm_liters'] as num).toStringAsFixed(1)} L',
                  ),
                  trailing: Text(displayDate(log['log_date'] as String?)),
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _logMilk() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BulkMilkingScreen(initialAnimalId: widget.animal.id),
      ),
    );
    if (mounted) setState(_reload);
  }
}

class _AverageCard extends StatelessWidget {
  const _AverageCard({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 4),
          Text(
            '${value.toStringAsFixed(1)} L',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
        ],
      ),
    ),
  );
}

class _MilkTrendPainter extends CustomPainter {
  _MilkTrendPainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;
    for (var index = 1; index < 4; index++) {
      final y = size.height * index / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (values.length < 2) return;
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final spread = math.max(maxValue - minValue, 1);
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final y =
          size.height -
          ((values[index] - minValue) / spread * (size.height * 0.78)) -
          size.height * 0.1;
      points.add(Offset(x, y));
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _MilkTrendPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class _MedicalTab extends StatefulWidget {
  const _MedicalTab({required this.animal});

  final Cattle animal;

  @override
  State<_MedicalTab> createState() => _MedicalTabState();
}

class _MedicalTabState extends State<_MedicalTab> {
  late Future<List<Map<String, Object?>>> _records;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _records = context.read<FarmController>().database.getMedicalRecords(
      widget.animal.id,
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, Object?>>>(
    future: _records,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _LoadError(message: snapshot.error.toString());
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final records = snapshot.data!;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Health history',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _addRecord,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add record'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (records.isEmpty)
            const _EmptySection(message: 'No medical records yet.')
          else
            ...records.map(
              (record) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.medical_services_outlined),
                  ),
                  title: Text(
                    record['title'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    '${record['record_type']}  ·  ${displayDate(record['record_date'] as String?)}'
                    '${record['next_due_date'] == null ? '' : '\nNext due ${displayDate(record['next_due_date'] as String?)}'}',
                  ),
                  isThreeLine: record['next_due_date'] != null,
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _addRecord() async {
    final saved = await showMedicalRecordDialog(
      context,
      animalIds: [widget.animal.id],
    );
    if (saved && mounted) {
      setState(_reload);
    }
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text('Could not load records: $message'),
    ),
  );
}

Future<DateTime?> _pickDate(BuildContext context, DateTime initialDate) =>
    showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1950),
      lastDate: DateTime(2101),
    );
