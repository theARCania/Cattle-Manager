import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';
import 'edit_cattle_screen.dart';

/// The cattle card: sheet fields plus the few actions he actually uses.
class CattleScreen extends StatefulWidget {
  const CattleScreen({required this.cattleId, super.key});

  final int cattleId;

  @override
  State<CattleScreen> createState() => _CattleScreenState();
}

class _CattleScreenState extends State<CattleScreen> {
  late Future<_Extras> _extras = _loadExtras();

  Future<_Extras> _loadExtras() async {
    final db = context.read<FarmController>().db;
    return _Extras(
      await db.healthForCow(widget.cattleId),
      await db.weeklyMilkForCow(widget.cattleId),
      await db.breedingHistory(widget.cattleId),
    );
  }

  void _reload() => setState(() => _extras = _loadExtras());

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    final c = farm.byId(widget.cattleId);
    if (c == null) return const Scaffold(body: Center(child: Text('Not found')));

    return Scaffold(
      appBar: AppBar(
        title: Text(c.tag == null ? c.displayName : '${c.displayName}  ${c.tag}'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => EditCattleScreen(cattle: c)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (c.isSold)
            Card(
              color: const Color(0xFFFFF3E0),
              child: ListTile(
                title: Text('Sold on ${displayDate(c.soldDate)}', style: const TextStyle(fontSize: 18)),
                subtitle: c.soldNote == null ? null : Text(c.soldNote!),
                trailing: TextButton(
                  onPressed: () => farm.undoSale(c.id!),
                  child: const Text('Undo sale'),
                ),
              ),
            ),
          Row(
            children: [
              InkWell(
                onTap: c.isSold ? null : () => _changeStage(c),
                child: StageChip(c.stage, large: true),
              ),
              const SizedBox(width: 12),
              if (!c.isSold)
                TextButton(onPressed: () => _changeStage(c), child: const Text('Change stage')),
            ],
          ),
          const SizedBox(height: 12),
          _Fields(c),
          const SizedBox(height: 16),
          if (!c.isSold) ..._actions(c),
          FutureBuilder<_Extras>(
            future: _extras,
            builder: (context, snap) {
              final x = snap.data;
              if (x == null) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Section(
                    title: 'Health',
                    action: c.isSold ? null : TextButton.icon(
                      onPressed: () => _addHealth(c),
                      icon: const Icon(Icons.add),
                      label: const Text('Add'),
                    ),
                    children: [
                      for (final h in x.health)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${h['type']}${h['notes'] == null ? '' : ' · ${h['notes']}'}'),
                          subtitle: Text(
                            '${displayDate(h['date'] as String?)}'
                            '${h['next_due'] == null ? '' : '   Next: ${displayDate(h['next_due'] as String?)}'}',
                          ),
                          onLongPress: () => _deleteHealth((h['id']! as num).toInt()),
                        ),
                    ],
                  ),
                  if (c.isCow || x.milk.isNotEmpty)
                    _Section(
                      title: 'Sunday milk',
                      children: [
                        for (final m in x.milk)
                          _MilkLine(
                            m['date'] as String?,
                            (m['morning'] as num).toDouble(),
                            (m['evening'] as num).toDouble(),
                          ),
                      ],
                    ),
                  if (x.breeding.isNotEmpty)
                    _Section(
                      title: 'AI history',
                      children: [
                        for (final b in x.breeding)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${displayDate(b['ai_date'] as String?)}  ${b['bull'] ?? ''}',
                              style: const TextStyle(fontSize: 16),
                            ),
                            trailing: Text(
                              b['calving_date'] != null
                                  ? 'Calved ${displayDate(b['calving_date'] as String?)}'
                                  : b['result'] == 'Empty'
                                  ? 'Not pregnant'
                                  : '${b['result']}',
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(Cattle c) {
    final farm = context.read<FarmController>();
    final canAi = (c.isCow || c.stage == heifer) &&
        !aiStages.contains(c.stage) &&
        !pregnantStages.contains(c.stage);
    Widget big(String label, IconData icon, VoidCallback onTap, {Color? color}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          backgroundColor: color,
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
    return [
      if (canAi) big('AI done', Icons.vaccines, () => _logAi(c)),
      if (aiStages.contains(c.stage)) ...[
        big('Check: Pregnant', Icons.check_circle, () => _confirmCheck(c, true)),
        big('Check: Not pregnant', Icons.cancel, () => _confirmCheck(c, false), color: Colors.blueGrey),
      ],
      if (pregnantStages.contains(c.stage)) big('Calved', Icons.child_friendly, () => _calved(c)),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: const Color(0xFFB3261E),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          onPressed: () => _sell(c, farm),
          icon: const Icon(Icons.sell_outlined),
          label: Text(c.sellLabel),
        ),
      ),
    ];
  }

  Future<void> _changeStage(Cattle c) async {
    final stage = await pickStage(context, current: c.stage);
    if (stage != null && stage != c.stage && mounted) {
      await context.read<FarmController>().setStage(c.id!, stage);
    }
  }

  Future<void> _logAi(Cattle c) async {
    var date = today();
    final bullCtrl = TextEditingController(text: c.bull ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('AI done'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateField(
                label: 'AI Date',
                value: isoDate(date),
                onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bullCtrl,
                decoration: const InputDecoration(labelText: 'Ai/Bull'),
              ),
              const SizedBox(height: 12),
              Text('Check on ${displayDate(isoDate(date.add(const Duration(days: 75))))}'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await context.read<FarmController>().logAi(c.id!, date, bullCtrl.text);
      _reload();
    }
  }

  Future<void> _confirmCheck(Cattle c, bool pregnant) async {
    final due = c.aiDate == null ? null : addDays(c.aiDate!, 285);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(pregnant ? 'Pregnant?' : 'Not pregnant?'),
        content: Text(
          pregnant
              ? 'Stage becomes ${c.isMilking ? milkPr : dryPr}.${due == null ? '' : '\nDue Date ${displayDate(due)}'}'
              : 'AI is cleared. Stage goes back to ${c.isMilking ? milking : (c.lactNo ?? 0) == 0 && c.lactDate == null ? heifer : dry}.',
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<FarmController>().checkResult(c.id!, pregnant: pregnant);
      _reload();
    }
  }

  Future<void> _calved(Cattle c) async {
    var date = today();
    String? calf = fCalf;
    final name = TextEditingController();
    final tag = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Calved'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DateField(
                  label: 'Calving date',
                  value: isoDate(date),
                  onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String?>(
                  segments: const [
                    ButtonSegment(value: fCalf, label: Text('F-Calf')),
                    ButtonSegment(value: mCalf, label: Text('M-Calf')),
                    ButtonSegment(value: null, label: Text('No calf')),
                  ],
                  selected: {calf},
                  onSelectionChanged: (s) => setLocal(() => calf = s.first),
                ),
                if (calf != null) ...[
                  const SizedBox(height: 12),
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Calf name (optional)')),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tag,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Calf tag (optional)'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await context.read<FarmController>().calved(
        c.id!,
        date,
        calfStage: calf,
        calfName: name.text,
        calfTag: tag.text.trim().isEmpty ? null : tag.text.trim(),
      );
      if (mounted) toast(context, calf == null ? 'Saved' : 'Saved. Calf added to herd.');
      _reload();
    }
  }

  Future<void> _sell(Cattle c, FarmController farm) async {
    var date = today();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${c.sellLabel}: ${c.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DateField(
                label: 'Date of sale',
                value: isoDate(date),
                onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
              ),
              const SizedBox(height: 12),
              TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sell')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await farm.sell(c.id!, date, note.text);
      if (mounted) {
        toast(context, '${c.displayName} moved to Sold cattle.');
        Navigator.pop(context);
      }
    }
  }

  Future<void> _addHealth(Cattle c) async {
    var type = 'Vaccination';
    var date = today();
    DateTime? next;
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Health'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  items: const [
                    DropdownMenuItem(value: 'Vaccination', child: Text('Vaccination')),
                    DropdownMenuItem(value: 'Deworming', child: Text('Deworming')),
                    DropdownMenuItem(value: 'Treatment', child: Text('Treatment')),
                  ],
                  onChanged: (v) => setLocal(() => type = v ?? type),
                ),
                const SizedBox(height: 12),
                DateField(
                  label: 'Date',
                  value: isoDate(date),
                  onChanged: (v) => setLocal(() => date = DateTime.tryParse(v ?? '') ?? date),
                ),
                const SizedBox(height: 12),
                DateField(
                  label: 'Next due (optional)',
                  value: next == null ? null : isoDate(next!),
                  onChanged: (v) => setLocal(() => next = v == null ? null : DateTime.tryParse(v)),
                ),
                const SizedBox(height: 12),
                TextField(controller: notes, decoration: const InputDecoration(labelText: 'Name / notes')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await context.read<FarmController>().addHealth(c.id!, type, date, next, notes.text);
      _reload();
    }
  }

  Future<void> _deleteHealth(int recordId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this health entry?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<FarmController>().deleteHealth(recordId);
      _reload();
    }
  }
}

class _Extras {
  const _Extras(this.health, this.milk, this.breeding);

  final List<Map<String, Object?>> health;
  final List<Map<String, Object?>> milk;
  final List<Map<String, Object?>> breeding;
}

class _Fields extends StatelessWidget {
  const _Fields(this.c);

  final Cattle c;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (c.aiDate != null) ('AI Date', displayDate(c.aiDate)),
      if (c.checkDate != null) ('Check', displayDate(c.checkDate)),
      if (c.dueDate != null) ('Due Date', displayDate(c.dueDate)),
      if (c.bull != null) ('Ai/Bull', c.bull!),
      if (c.dob != null) ('D.O.B', '${displayDate(c.dob)}   (${ageLabel(c.dob)})'),
      if (c.mother != null) ('Mother', c.mother!),
      if (c.father != null) ('Father', c.father!),
      if (c.lactNo != null) ('Lact.', '${c.lactNo}'),
      if (c.lactDate != null) ('Lact. Date', displayDate(c.lactDate)),
      if (c.comments != null) ('Comments', c.comments!),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(label, style: const TextStyle(fontSize: 16, color: Colors.black54)),
                    ),
                    Expanded(
                      child: Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.action});

  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            ?action,
          ],
        ),
        if (children.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('Nothing yet', style: TextStyle(color: Colors.black45)),
          )
        else
          ...children,
        const Divider(),
      ],
    ),
  );
}

class _MilkLine extends StatelessWidget {
  const _MilkLine(this.date, this.morning, this.evening);

  final String? date;
  final double morning;
  final double evening;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(displayDate(date), style: const TextStyle(fontSize: 16))),
        Text('M ${_l(morning)}   E ${_l(evening)}   = ${_l(morning + evening)} L',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

String _l(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
