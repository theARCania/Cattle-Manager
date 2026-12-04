import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';

const custom = 'Custom';

/// Add a health record. With [cattleId] it is for that one animal; without it
/// it is a herd event (vaccination / deworming) for a whole group at once.
class HealthEventScreen extends StatefulWidget {
  const HealthEventScreen({this.cattleId, super.key});

  final int? cattleId;

  @override
  State<HealthEventScreen> createState() => _HealthEventScreenState();
}

class _HealthEventScreenState extends State<HealthEventScreen> {
  String _type = 'Vaccination';
  DateTime _date = today();
  DateTime? _next;
  bool _nextByHand = false;
  final _notes = TextEditingController();
  String _group = 'All Cattle';
  final Set<int> _picked = {};
  String _search = '';

  bool get _single => widget.cattleId != null;

  @override
  void initState() {
    super.initState();
    _autofill();
  }

  /// Next due follows the date and type until it is picked by hand.
  void _autofill() {
    if (_nextByHand) return;
    final days = context.read<FarmController>().nextDueDays(_type);
    _next = days == null ? null : _date.add(Duration(days: days));
  }

  List<Cattle> _targets(FarmController farm) {
    if (_single) return [?farm.byId(widget.cattleId!)];
    if (_group == custom) return farm.herd.where((c) => _picked.contains(c.id)).toList();
    final ward = wardInfo(_group);
    if (ward != null) return farm.herd.where((c) => c.ward == ward.key).toList();
    final set = eventGroups[_group]!;
    return farm.herd.where((c) => set.contains(c.stage)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    final targets = _targets(farm);
    const gap = SizedBox(height: 12);
    final types = _single ? const ['Vaccination', 'Deworming', 'Treatment'] : const ['Vaccination', 'Deworming'];
    return Scaffold(
      appBar: AppBar(title: Text(_single ? 'Health · ${farm.byId(widget.cattleId!)?.displayName ?? ''}' : 'Add event')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          SegmentedButton<String>(
            segments: [for (final t in types) ButtonSegment(value: t, label: Text(t))],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _autofill();
            }),
          ),
          gap,
          DateField(
            label: 'Date',
            value: isoDate(_date),
            onChanged: (v) => setState(() {
              _date = DateTime.tryParse(v ?? '') ?? _date;
              _autofill();
            }),
          ),
          gap,
          DateField(
            label: 'Next due *',
            value: _next == null ? null : isoDate(_next!),
            onChanged: (v) => setState(() {
              _next = v == null ? null : DateTime.tryParse(v);
              _nextByHand = _next != null;
            }),
          ),
          gap,
          TextField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Name / notes'),
          ),
          if (!_single) ...[
            const SizedBox(height: 20),
            const Text('Which cattle?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in [...eventGroups.keys, for (final w in wards) w.key, custom])
                  ChoiceChip(
                    label: Text(wardInfo(g)?.label ?? g, style: const TextStyle(fontSize: 16)),
                    selected: _group == g,
                    onSelected: (_) => setState(() => _group = g),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${targets.length} cattle selected',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (_group == custom) ..._customList(farm),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _save(targets),
        icon: const Icon(Icons.save),
        label: const Text('Save', style: TextStyle(fontSize: 18)),
      ),
    );
  }

  List<Widget> _customList(FarmController farm) {
    final q = _search.trim().toLowerCase();
    final list = farm.herd.where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || (c.tag ?? '') == q).toList();
    return [
      const SizedBox(height: 8),
      TextField(
        decoration: const InputDecoration(
          hintText: 'Search name or tag',
          prefixIcon: Icon(Icons.search),
          isDense: true,
        ),
        onChanged: (v) => setState(() => _search = v),
      ),
      for (final c in list)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _picked.contains(c.id),
          onChanged: (v) => setState(() => v == true ? _picked.add(c.id!) : _picked.remove(c.id)),
          title: Text(c.label, style: const TextStyle(fontSize: 17)),
          secondary: StageChip(c.stage),
        ),
    ];
  }

  Future<void> _save(List<Cattle> targets) async {
    final next = _next;
    if (next == null) {
      toast(context, 'Next due date is required');
      return;
    }
    if (targets.isEmpty) {
      toast(context, 'No cattle selected');
      return;
    }
    await context.read<FarmController>().addHealthMany(targets.map((c) => c.id!), _type, _date, next, _notes.text);
    if (!mounted) return;
    toast(context, _single ? 'Saved' : '$_type saved for ${targets.length} cattle');
    Navigator.pop(context, true);
  }
}
