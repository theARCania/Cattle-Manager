import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';
import 'cattle_screen.dart';
import 'edit_cattle_screen.dart';
import 'health_event_screen.dart';
import 'herd_screen.dart';

const _groupGreen = Color(0xFFB7D7A8);
const _border = Color(0xFF9E9E9E);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Null when not selecting; otherwise the keys of the ticked reminders.
  Set<String>? _picked;

  void _openList(String title, Widget body, {String? shareWard}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (shareWard != null)
              IconButton(
                tooltip: 'Share list (WhatsApp)',
                icon: const Icon(Icons.share),
                onPressed: () => shareText(context, context.read<FarmController>().wardShareText(shareWard)),
              ),
          ],
        ),
        body: body,
      ),
    ),
  );

  /// The old Herd tab's Add: Add Cattle or Add Event (vaccination / deworming).
  Future<void> _add() async {
    final screen = await showModalBottomSheet<Widget>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.pets, size: 30),
              title: const Text('Add Cattle', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              onTap: () => Navigator.pop(context, const EditCattleScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.vaccines, size: 30),
              title: const Text('Add Event', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              subtitle: const Text('Vaccination or deworming for many cattle'),
              onTap: () => Navigator.pop(context, const HealthEventScreen()),
            ),
          ],
        ),
      ),
    );
    if (screen != null && mounted) {
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    final picked = _picked;
    // Drop ticks for reminders that have gone away (e.g. after a heat check).
    picked?.retainAll(farm.reminders.map((r) => r.key));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        InkWell(
          onTap: () => _openList('All cattle', const HerdScreen(autofocus: true)),
          child: const InputDecorator(
            decoration: InputDecoration(prefixIcon: Icon(Icons.search), isDense: true),
            child: Text('Search name or tag', style: TextStyle(fontSize: 17, color: Colors.black54)),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(border: Border.all(color: _border)),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                color: _groupGreen,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: const Text(
                  'Total Cattle Count',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              for (final row in countRows) _CountLine(row: row, count: farm.count(row.stages)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final w in wards)
              _Tile(
                onTap: () => _openList(w.label, HerdScreen(ward: w.key), shareWard: w.key),
                top: Text(
                  '${farm.wardCount(w.key)}',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: w.color),
                ),
                label: w.label,
              ),
            _Tile(
              onTap: _add,
              color: Theme.of(context).colorScheme.primaryContainer,
              top: const Icon(Icons.add, size: 30),
              label: 'Add',
            ),
          ],
        ),
        if (farm.reminders.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text('Coming up', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              if (picked == null)
                TextButton.icon(
                  onPressed: () => setState(() => _picked = {}),
                  icon: const Icon(Icons.checklist),
                  label: const Text('Select'),
                )
              else ...[
                TextButton(
                  onPressed: () => setState(
                    () => picked.length == farm.reminders.length
                        ? picked.clear()
                        : picked.addAll(farm.reminders.map((r) => r.key)),
                  ),
                  child: Text(picked.length == farm.reminders.length ? 'None' : 'All'),
                ),
                TextButton(onPressed: () => setState(() => _picked = null), child: const Text('Cancel')),
              ],
            ],
          ),
          if (picked != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: picked.isEmpty
                    ? null
                    : () async {
                        final chosen = farm.reminders.where((r) => picked.contains(r.key));
                        await shareText(context, farm.shareText(chosen));
                        if (mounted) setState(() => _picked = null);
                      },
                icon: const Icon(Icons.share),
                label: Text('Share ${picked.length} (WhatsApp…)', style: const TextStyle(fontSize: 17)),
              ),
            ),
          for (final r in farm.reminders)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: picked == null
                  ? null
                  : Checkbox(
                      value: picked.contains(r.key),
                      onChanged: (v) => setState(() => v == true ? picked.add(r.key) : picked.remove(r.key)),
                    ),
              title: Text('${r.what} · ${r.label}', style: const TextStyle(fontSize: 16)),
              trailing: Text(
                displayDate(r.date),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: r.overdue ? const Color(0xFFC62828) : null,
                ),
              ),
              onTap: picked != null
                  ? () => setState(() => picked.contains(r.key) ? picked.remove(r.key) : picked.add(r.key))
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => CattleScreen(cattleId: r.cattleId)),
                    ),
            ),
        ],
      ],
    );
  }
}

/// One of the four cards under the count table (three wards and Add).
class _Tile extends StatelessWidget {
  const _Tile({required this.onTap, required this.top, required this.label, this.color});

  final VoidCallback onTap;
  final Widget top;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Card(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 84,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                top,
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _CountLine extends StatelessWidget {
  const _CountLine({required this.row, required this.count});

  final CountRow row;
  final int count;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: row.warn ? const Color(0xFFD32F2F) : Colors.black,
    );
    return Material(
      color: row.total ? _groupGreen : Colors.white,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: Text('${row.label} ($count)')),
              body: HerdScreen(only: row.stages),
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _border, width: 0.6)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(row.label, style: style)),
              Text('$count', style: style),
            ],
          ),
        ),
      ),
    );
  }
}
