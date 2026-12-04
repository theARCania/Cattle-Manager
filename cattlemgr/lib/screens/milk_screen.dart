import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';

String _l(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Daily whole-herd milk (morning + evening) and the Sunday per-cow entry.
class MilkScreen extends StatefulWidget {
  const MilkScreen({super.key});

  @override
  State<MilkScreen> createState() => _MilkScreenState();
}

class _MilkScreenState extends State<MilkScreen> {
  DateTime _date = today();
  final _morning = TextEditingController();
  final _evening = TextEditingController();
  late Future<List<Map<String, Object?>>> _history = _load();

  Future<List<Map<String, Object?>>> _load() async {
    final rows = await context.read<FarmController>().db.dailyMilk();
    final current = rows.where((r) => r['date'] == isoDate(_date)).firstOrNull;
    _morning.text = current == null ? '' : _l((current['morning']! as num).toDouble());
    _evening.text = current == null ? '' : _l((current['evening']! as num).toDouble());
    return rows;
  }

  double get _total => (double.tryParse(_morning.text) ?? 0) + (double.tryParse(_evening.text) ?? 0);

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const WeeklyMilkScreen()),
          ),
          icon: const Icon(Icons.calendar_view_week),
          label: const Text('Sunday cow-wise entry'),
        ),
        const SizedBox(height: 20),
        const Text('Daily total milk', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DateField(
          label: 'Date',
          value: isoDate(_date),
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _date = DateTime.parse(v);
              _history = _load();
            });
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _litres(_morning, 'Morning (L)')),
            const SizedBox(width: 12),
            Expanded(child: _litres(_evening, 'Evening (L)')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text('Total: ${_l(_total)} L', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 50)),
              onPressed: () async {
                await context.read<FarmController>().saveDailyMilk(
                  _date,
                  double.tryParse(_morning.text) ?? 0,
                  double.tryParse(_evening.text) ?? 0,
                );
                if (!context.mounted) return;
                toast(context, 'Saved');
                setState(() => _history = _load());
              },
              child: const Text('Save', style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Text('Last days', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        FutureBuilder(
          future: _history,
          builder: (context, snap) {
            final rows = snap.data ?? const [];
            if (rows.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Nothing yet', style: TextStyle(color: Colors.black45)),
              );
            }
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(child: Text(displayDate(r['date'] as String?), style: const TextStyle(fontSize: 16))),
                        Text(
                          'M ${_l((r['morning']! as num).toDouble())}   '
                          'E ${_l((r['evening']! as num).toDouble())}   '
                          '= ${_l((r['morning']! as num).toDouble() + (r['evening']! as num).toDouble())} L',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _litres(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    style: const TextStyle(fontSize: 20),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
  );
}

/// Once a week (Sunday): morning and evening litres for each milking cow.
class WeeklyMilkScreen extends StatefulWidget {
  const WeeklyMilkScreen({super.key});

  @override
  State<WeeklyMilkScreen> createState() => _WeeklyMilkScreenState();
}

class _WeeklyMilkScreenState extends State<WeeklyMilkScreen> {
  late DateTime _date = today().subtract(Duration(days: today().weekday % 7));
  final _fields = <int, (TextEditingController, TextEditingController)>{};

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    final rows = await context.read<FarmController>().db.weeklyMilkForDate(isoDate(_date));
    for (final f in _fields.values) {
      f.$1.clear();
      f.$2.clear();
    }
    for (final r in rows) {
      final f = _field((r['cattle_id']! as num).toInt());
      f.$1.text = _l((r['morning']! as num).toDouble());
      f.$2.text = _l((r['evening']! as num).toDouble());
    }
    if (mounted) setState(() {});
  }

  (TextEditingController, TextEditingController) _field(int id) =>
      _fields.putIfAbsent(id, () => (TextEditingController(), TextEditingController()));

  @override
  Widget build(BuildContext context) {
    final cows = context.watch<FarmController>().herd.where((c) => c.isMilking).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Sunday milk')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DateField(
              label: 'Date',
              value: isoDate(_date),
              onChanged: (v) {
                if (v == null) return;
                _date = DateTime.parse(v);
                _loadExisting();
              },
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
              itemCount: cows.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final c = cows[i];
                final f = _field(c.id!);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          c.tag == null ? c.displayName : '${c.displayName} ${c.tag}',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Expanded(flex: 2, child: _box(f.$1, 'M')),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: _box(f.$2, 'E')),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final entries = <int, ({double morning, double evening})>{};
          for (final c in cows) {
            final f = _field(c.id!);
            if (f.$1.text.trim().isEmpty && f.$2.text.trim().isEmpty) continue;
            entries[c.id!] = (
              morning: double.tryParse(f.$1.text) ?? 0,
              evening: double.tryParse(f.$2.text) ?? 0,
            );
          }
          await context.read<FarmController>().saveWeeklyMilk(_date, entries);
          if (!context.mounted) return;
          toast(context, 'Saved ${entries.length} cows');
          Navigator.pop(context);
        },
        icon: const Icon(Icons.save),
        label: const Text('Save', style: TextStyle(fontSize: 18)),
      ),
    );
  }

  Widget _box(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 18),
    decoration: InputDecoration(labelText: label, isDense: true),
  );
}
