import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cash.dart' show rupees;
import '../models/cattle.dart';
import '../models/milk_math.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';
import '../data/farm_database.dart' show heatDays, noHeat;
import 'edit_cattle_screen.dart';
import 'health_event_screen.dart';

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
      await db.weeklyMilkForCow(widget.cattleId, limit: null),
      await db.breedingHistory(widget.cattleId),
      await db.lactations(widget.cattleId),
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
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => EditCattleScreen(cattle: c))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _Photo(cattle: c, file: farm.photoFile(c), onEdit: () => _editPhoto(c)),
          const SizedBox(height: 12),
          if (c.isSold)
            Card(
              color: const Color(0xFFFFF3E0),
              child: ListTile(
                title: Text('Sold on ${displayDate(c.soldDate)}', style: const TextStyle(fontSize: 18)),
                subtitle: c.soldNote == null ? null : Text(c.soldNote!),
                trailing: TextButton(onPressed: () => farm.undoSale(c.id!), child: const Text('Undo sale')),
              ),
            ),
          if (c.isDeceased)
            Card(
              color: const Color(0xFFECEFF1),
              child: ListTile(
                title: Text('Died on ${displayDate(c.deceasedDate)}', style: const TextStyle(fontSize: 18)),
                subtitle: c.deceasedNote == null ? null : Text(c.deceasedNote!),
                trailing: TextButton(onPressed: () => farm.undoDeceased(c.id!), child: const Text('Undo')),
              ),
            ),
          Row(
            children: [
              InkWell(onTap: c.isGone ? null : () => _changeStage(c), child: StageChip(c.stage, large: true)),
              const SizedBox(width: 12),
              if (!c.isGone) TextButton(onPressed: () => _changeStage(c), child: const Text('Change stage')),
            ],
          ),
          if (!c.isGone)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  if (c.ward != null) WardChip(c.ward!),
                  TextButton.icon(
                    onPressed: () => _changeWard(c),
                    icon: const Icon(Icons.local_hospital_outlined),
                    label: Text(c.ward == null ? 'Put in ward' : 'Change ward'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          _Fields(c),
          const SizedBox(height: 16),
          FutureBuilder<_Extras>(
            future: _extras,
            builder: (context, snap) {
              final x = snap.data;
              if (x == null) return const SizedBox.shrink();
              final cycle = x.aiThisCycle(c);
              final repeats = cycle.where((b) => b['result'] == 'Repeat' || b['result'] == 'Empty').length;
              final offspring = farm.offspringOf(c);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!c.isGone) ..._actions(c, x),
                  _Section(
                    title: 'Health',
                    action: c.isGone
                        ? null
                        : TextButton.icon(
                            onPressed: () => _addHealth(c),
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                    children: [
                      if (cycle.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'AI done ${cycle.length} time${cycle.length == 1 ? '' : 's'} this cycle'
                            '${repeats == 0 ? '' : '  ($repeats failed)'}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: repeats >= 2 ? const Color(0xFFC62828) : null,
                            ),
                          ),
                        ),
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
                  if (c.isCow || x.lactations.isNotEmpty)
                    _Section(
                      title: 'Lactations',
                      children: [
                        for (final (i, l) in x.lactations.indexed)
                          _LactationTile(
                            lactation: l,
                            calf: l['calf_id'] == null ? null : farm.byId((l['calf_id']! as num).toInt()),
                            milk: x.milkBetween(
                              l['calving_date']! as String,
                              i == 0 ? null : x.lactations[i - 1]['calving_date'] as String?,
                            ),
                            total: x.totalBetween(
                              l['calving_date']! as String,
                              i == 0 ? null : x.lactations[i - 1]['calving_date'] as String?,
                              milkingNow: i == 0 && c.isMilking && !c.isGone,
                            ),
                          ),
                      ],
                    ),
                  if (c.isCow || x.milk.isNotEmpty)
                    _Section(
                      title: 'Sunday milk',
                      children: [
                        for (final m in x.milk.take(12))
                          _MilkLine(
                            m['date'] as String?,
                            (m['morning'] as num).toDouble(),
                            (m['evening'] as num).toDouble(),
                            estimated: m['estimated'] == 1,
                          ),
                      ],
                    ),
                  if (!c.isMale && (c.isCow || offspring.isNotEmpty))
                    _Section(
                      title: 'Offspring (${offspring.length})',
                      children: [
                        for (final o in offspring)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(o.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              [
                                if (o.dob != null) 'Born ${displayDate(o.dob)}',
                                if (o.father != null) 'Father ${o.father}',
                                if (o.isSold) 'Sold',
                                if (o.isDeceased) 'Died ${displayDate(o.deceasedDate)}',
                              ].join(' · '),
                            ),
                            trailing: StageChip(o.stage),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(builder: (_) => CattleScreen(cattleId: o.id!)),
                            ),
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
                                  : b['result'] == 'Repeat'
                                  ? 'Repeat (heat)'
                                  : b['heat'] == noHeat && b['result'] == 'Pending'
                                  ? 'No heat · Pending'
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

  List<Widget> _actions(Cattle c, _Extras x) {
    final canAi = (c.isCow || c.stage == heifer) && !aiStages.contains(c.stage) && !pregnantStages.contains(c.stage);
    final ai = x.currentAi(c);
    final heatDue = aiStages.contains(c.stage) && ai != null && ai['heat'] == null && ai['result'] == 'Pending';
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
      if (heatDue) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Heat check on ${displayDate(addDays(c.aiDate!, heatDays))} (day $heatDays)',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Row(
          children: [
            Expanded(child: big('Came in heat', Icons.replay, () => _heat(c, true), color: const Color(0xFFC62828))),
            const SizedBox(width: 10),
            Expanded(child: big('No heat', Icons.check, () => _heat(c, false))),
          ],
        ),
      ],
      if (aiStages.contains(c.stage)) ...[
        big('Check: Pregnant', Icons.check_circle, () => _confirmCheck(c, true)),
        big('Check: Not pregnant', Icons.cancel, () => _confirmCheck(c, false), color: Colors.blueGrey),
      ],
      if (pregnantStages.contains(c.stage)) big('Calved', Icons.child_friendly, () => _calved(c)),
      const SizedBox(height: 6),
    ];
  }

  /// Take or choose a photo (camera only on the phone), or remove it.
  Future<void> _editPhoto(Cattle c) async {
    final farm = context.read<FarmController>();
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isDesktop)
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Take photo', style: TextStyle(fontSize: 18)),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(isDesktop ? 'Choose picture' : 'Choose from gallery', style: const TextStyle(fontSize: 18)),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            if (c.photo != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo', style: TextStyle(fontSize: 18)),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    try {
      if (choice == 'remove') {
        await farm.removePhoto(c.id!);
        return;
      }
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked != null) await farm.setPhoto(c.id!, picked.path);
    } catch (e) {
      if (mounted) toast(context, 'Could not save photo: $e');
    }
  }

  Future<void> _changeWard(Cattle c) async {
    final w = await pickWard(context, current: c.ward);
    if (w != null && mounted) {
      await context.read<FarmController>().setWard(c.id!, w.isEmpty ? null : w);
    }
  }

  /// Day-20 heat check. Back in heat = the AI failed; offer the next AI now.
  Future<void> _heat(Cattle c, bool cameInHeat) async {
    final farm = context.read<FarmController>();
    await farm.heatResult(c.id!, cameInHeat: cameInHeat);
    _reload();
    if (!cameInHeat || !mounted) return;
    final again = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('AI failed'),
        content: const Text('Do the AI again now?', style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('AI done')),
        ],
      ),
    );
    final updated = farm.byId(c.id!);
    if (again == true && mounted && updated != null) await _logAi(updated);
  }

  Future<void> _changeStage(Cattle c) async {
    final stage = await pickStage(context, current: c.stage);
    if (stage != null && stage != c.stage && mounted) {
      await context.read<FarmController>().setStage(c.id!, stage);
    }
  }

  Future<void> _logAi(Cattle c) async {
    var date = today();
    final farm = context.read<FarmController>();
    final bullCtrl = TextEditingController(text: c.bull ?? await farm.db.lastBull(c.id!) ?? '');
    if (!mounted) return;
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
              SuggestField(controller: bullCtrl, label: 'Ai/Bull', options: context.read<FarmController>().bullNames),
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
              : 'AI is cleared. Stage goes back to ${c.isMilking
                    ? milking
                    : (c.lactNo ?? 0) == 0 && c.lactDate == null
                    ? heifer
                    : dry}.',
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
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Calf name (optional)'),
                  ),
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

  Future<void> _addHealth(Cattle c) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => HealthEventScreen(cattleId: c.id)),
    );
    if (saved == true) _reload();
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
  const _Extras(this.health, this.milk, this.breeding, this.lactations);

  final List<Map<String, Object?>> health;

  /// All Sunday entries, newest first.
  final List<Map<String, Object?>> milk;
  final List<Map<String, Object?>> breeding;
  final List<Map<String, Object?>> lactations;

  /// The AI record behind the cow's current AI date, if any.
  Map<String, Object?>? currentAi(Cattle c) =>
      c.aiDate == null ? null : breeding.where((b) => b['ai_date'] == c.aiDate).firstOrNull;

  /// AIs since the last calving: how many tries this pregnancy is taking.
  List<Map<String, Object?>> aiThisCycle(Cattle c) =>
      breeding.where((b) => (b['ai_date']! as String).compareTo(c.lactDate ?? '') > 0).toList();

  /// Average litres per day (Sunday morning + evening) between two dates.
  ({double avg, int sundays})? milkBetween(String from, String? until) {
    final rows = milk.where((m) {
      final d = m['date']! as String;
      return d.compareTo(from) >= 0 && (until == null || d.compareTo(until) < 0);
    }).toList();
    if (rows.isEmpty) return null;
    final sum = rows.fold<double>(
      0,
      (t, m) => t + (m['morning']! as num).toDouble() + (m['evening']! as num).toDouble(),
    );
    return (avg: sum / rows.length, sundays: rows.length);
  }

  /// Total litres of the lactation that began at [from] (see [lactationTotal]).
  ({double total, int days})? totalBetween(String from, String? until, {required bool milkingNow}) {
    final tests = [
      for (final m in milk)
        if ((m['date']! as String).compareTo(from) >= 0 &&
            (until == null || (m['date']! as String).compareTo(until) < 0))
          (date: m['date']! as String, litres: (m['morning']! as num).toDouble() + (m['evening']! as num).toDouble()),
    ];
    return lactationTotal(calving: from, tests: tests, ongoing: until == null && milkingNow);
  }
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
            Expanded(
              child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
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
  const _MilkLine(this.date, this.morning, this.evening, {this.estimated = false});

  final String? date;
  final double morning;
  final double evening;

  /// Filled in by Autofill rather than measured.
  final bool estimated;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text('${displayDate(date)}${estimated ? '  (est.)' : ''}', style: const TextStyle(fontSize: 16)),
        ),
        Text(
          'Morn ${_l(morning)}  Eve ${_l(evening)}  Day ${_l(morning + evening)} L',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

String _l(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class _LactationTile extends StatelessWidget {
  const _LactationTile({required this.lactation, required this.calf, required this.milk, required this.total});

  final Map<String, Object?> lactation;
  final Cattle? calf;
  final ({double avg, int sundays})? milk;
  final ({double total, int days})? total;

  @override
  Widget build(BuildContext context) {
    final l = lactation;
    final attempts = l['ai_attempts'] as num?;
    final lines = [
      if (l['bull'] != null) 'Ai/Bull: ${l['bull']}${attempts == null ? '' : '  (AI ×$attempts)'}',
      if (calf != null) 'Calf: ${calf!.label} · ${calf!.stage}',
      milk == null
          ? 'Avg milk: no Sunday entries yet'
          : 'Avg milk: ${_l(milk!.avg)} L/day  (${milk!.sundays} Sunday${milk!.sundays == 1 ? '' : 's'})',
      if (total != null) 'Total milk: ${rupees(total!.total.roundToDouble())} L  (${total!.days} days)',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lact. ${l['lact_no']}  ·  Calved ${displayDate(l['calving_date'] as String?)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          for (final line in lines) Text(line, style: const TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}

/// Cow photo at the top of the card; tap to see it full screen.
class _Photo extends StatelessWidget {
  const _Photo({required this.cattle, required this.file, required this.onEdit});

  final Cattle cattle;
  final File? file;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final f = file;
    if (f == null || !f.existsSync()) {
      if (cattle.isGone) return const SizedBox.shrink();
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: onEdit,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add photo', style: TextStyle(fontSize: 17)),
      );
    }
    return Stack(
      children: [
        GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PhotoViewer(file: f, title: cattle.label),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(f, height: 230, width: double.infinity, fit: BoxFit.cover),
          ),
        ),
        if (!cattle.isGone)
          Positioned(
            right: 8,
            bottom: 8,
            child: IconButton.filledTonal(
              tooltip: 'Change photo',
              onPressed: onEdit,
              icon: const Icon(Icons.photo_camera),
            ),
          ),
      ],
    );
  }
}
