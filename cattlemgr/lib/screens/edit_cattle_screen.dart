import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';

/// Add or edit an animal with the same fields as the sheet.
class EditCattleScreen extends StatefulWidget {
  const EditCattleScreen({this.cattle, super.key});

  final Cattle? cattle;

  @override
  State<EditCattleScreen> createState() => _EditCattleScreenState();
}

class _EditCattleScreenState extends State<EditCattleScreen> {
  late final Cattle _old = widget.cattle ?? const Cattle(stage: fCalf);
  late final _name = TextEditingController(text: _old.name);
  late final _tag = TextEditingController(text: _old.tag ?? '');
  late final _bull = TextEditingController(text: _old.bull ?? '');
  late final _mother = TextEditingController(text: _old.mother ?? '');
  late final _father = TextEditingController(text: _old.father ?? '');
  late final _lact = TextEditingController(text: _old.lactNo?.toString() ?? '');
  late final _comments = TextEditingController(text: _old.comments ?? '');
  late String _stage = _old.stage;
  late String? _aiDate = _old.aiDate;
  late String? _checkDate = _old.checkDate;
  late String? _dueDate = _old.dueDate;
  late String? _dob = _old.dob;
  late String? _lactDate = _old.lactDate;

  bool get _isNew => widget.cattle == null;

  @override
  Widget build(BuildContext context) {
    final farm = context.read<FarmController>();
    final breeding = aiStages.contains(_stage) || pregnantStages.contains(_stage);
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Add cattle' : 'Edit ${_old.displayName}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          gap,
          TextField(
            controller: _tag,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Tag'),
          ),
          gap,
          InkWell(
            onTap: () async {
              final s = await pickStage(context, current: _stage);
              if (s != null) setState(() => _stage = s);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Stage'),
              child: Align(alignment: Alignment.centerLeft, child: StageChip(_stage)),
            ),
          ),
          if (breeding) ...[
            gap,
            DateField(label: 'AI Date', value: _aiDate, onChanged: (v) => setState(() => _aiDate = v)),
            gap,
            DateField(label: 'Check', value: _checkDate, onChanged: (v) => setState(() => _checkDate = v)),
            gap,
            DateField(label: 'Due Date', value: _dueDate, onChanged: (v) => setState(() => _dueDate = v)),
            gap,
            SuggestField(controller: _bull, label: 'Ai/Bull', options: farm.bullNames),
          ],
          gap,
          DateField(label: 'D.O.B', value: _dob, onChanged: (v) => setState(() => _dob = v)),
          gap,
          SuggestField(controller: _mother, label: 'Mother', options: farm.motherNames),
          gap,
          SuggestField(controller: _father, label: 'Father', options: farm.bullNames),
          gap,
          TextField(
            controller: _lact,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Lact.'),
          ),
          gap,
          DateField(label: 'Lact. Date', value: _lactDate, onChanged: (v) => setState(() => _lactDate = v)),
          gap,
          TextField(
            controller: _comments,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Comments'),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _save,
            child: const Text('Save', style: TextStyle(fontSize: 18)),
          ),
          if (!_isNew && !_old.isGone) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                foregroundColor: const Color(0xFFB3261E),
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              onPressed: _sell,
              icon: const Icon(Icons.sell_outlined),
              label: Text(_old.sellLabel),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                foregroundColor: Colors.black87,
                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              onPressed: _deceased,
              icon: const Icon(Icons.heart_broken_outlined),
              label: const Text('Mark deceased'),
            ),
          ],
          if (!_isNew) ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Delete (entered by mistake)'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _save() async {
    final farm = context.read<FarmController>();
    final tag = _tag.text.trim();
    if (tag.isNotEmpty) {
      final clash = farm.herd.where((c) => c.tag == tag && c.id != _old.id).toList();
      if (clash.isNotEmpty) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Tag $tag is already ${clash.first.displayName}'),
            content: const Text('Save anyway?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
            ],
          ),
        );
        if (ok != true) return;
      }
    }
    final breeding = aiStages.contains(_stage) || pregnantStages.contains(_stage);
    await farm.save(
      Cattle(
        id: _old.id,
        name: _name.text,
        tag: tag,
        stage: _stage,
        aiDate: breeding ? _aiDate : null,
        checkDate: breeding ? _checkDate : null,
        dueDate: breeding ? _dueDate : null,
        bull: breeding ? _bull.text : null,
        dob: _dob,
        mother: _mother.text,
        father: _father.text,
        lactNo: int.tryParse(_lact.text.trim()),
        lactDate: _lactDate,
        comments: _comments.text,
        soldDate: _old.soldDate,
        soldNote: _old.soldNote,
        ward: _old.ward,
        photo: _old.photo,
        sortOrder: _old.sortOrder,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  /// Moves the animal to Sold cattle with the sale date.
  Future<void> _sell() async {
    var date = today();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${_old.sellLabel}: ${_old.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateField(
                label: 'Date of sale',
                value: isoDate(date),
                onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sell')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<FarmController>().sell(_old.id!, date, note.text);
    messenger.showSnackBar(SnackBar(content: Text('${_old.displayName} moved to Sold cattle.')));
    nav.popUntil((route) => route.isFirst);
  }

  /// Died: leaves the herd and counts, stays in the mother's offspring list.
  Future<void> _deceased() async {
    var date = today();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Deceased: ${_old.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateField(
                label: 'Date of death',
                value: isoDate(date),
                onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Cause / note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Mark deceased')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<FarmController>().markDeceased(_old.id!, date, note.text);
    messenger.showSnackBar(SnackBar(content: Text('${_old.displayName} moved to Deceased cattle.')));
    nav.popUntil((route) => route.isFirst);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${_old.displayName}?'),
        content: const Text(
          'This removes it completely, for an animal added by mistake. If it was sold or died, use Sell or Mark deceased instead.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    await context.read<FarmController>().delete(_old.id!);
    nav.popUntil((route) => route.isFirst);
  }
}
