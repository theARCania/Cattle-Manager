import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';
import 'cattle_screen.dart';

/// Herd list. With [only], shows just those stages (opened from a home count).
class HerdScreen extends StatefulWidget {
  const HerdScreen({this.only, this.ward, this.autofocus = false, super.key});

  /// Open the keyboard on the search box straight away.
  final bool autofocus;

  final Set<String>? only;

  /// Start filtered to this ward (opened from a home ward row).
  final String? ward;

  @override
  State<HerdScreen> createState() => _HerdScreenState();
}

class _HerdScreenState extends State<HerdScreen> {
  String _search = '';
  String? _stage;
  late String? _ward = widget.ward;

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    final q = _search.trim().toLowerCase();
    final list = farm.herd.where((c) {
      if (widget.only != null && !widget.only!.contains(c.stage)) return false;
      if (_stage != null && c.stage != _stage) return false;
      if (_ward != null && c.ward != _ward) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) || (c.tag ?? '') == q;
    }).toList();
    // Pregnant: earliest due date first. AI: earliest check date first.
    final only = widget.only;
    final String? Function(Cattle)? dateOf = only == null || only.isEmpty
        ? null
        : only.every(pregnantStages.contains)
        ? (c) => c.dueDate
        : only.every(aiStages.contains)
        ? (c) => c.checkDate
        : null;
    if (dateOf != null) {
      list.sort((a, b) {
        final x = dateOf(a), y = dateOf(b);
        if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
        return x.compareTo(y);
      });
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  autofocus: widget.autofocus,
                  decoration: const InputDecoration(
                    hintText: 'Search name or tag',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              if (widget.only == null) ...[
                const SizedBox(width: 8),
                ActionChip(
                  label: _stage == null ? const Text('All') : StageChip(_stage!),
                  onPressed: () async {
                    final picked = await pickStage(context, current: _stage);
                    setState(() => _stage = picked == _stage ? null : picked);
                  },
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final w in wards)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    avatar: Icon(Icons.local_hospital, size: 18, color: w.color),
                    label: Text('${w.label} (${farm.wardCount(w.key)})', style: const TextStyle(fontSize: 15)),
                    selected: _ward == w.key,
                    onSelected: (on) => setState(() => _ward = on ? w.key : null),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('No cattle', style: TextStyle(fontSize: 17)))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _Row(cattle: list[i]),
                ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.cattle});

  final Cattle cattle;

  @override
  Widget build(BuildContext context) {
    final c = cattle;
    String? note;
    if (aiStages.contains(c.stage) && c.checkDate != null) note = 'Check ${displayDate(c.checkDate)}';
    if (pregnantStages.contains(c.stage) && c.dueDate != null) note = 'Due ${displayDate(c.dueDate)}';
    if (note == null && !c.isCow && c.dob != null) note = ageLabel(c.dob);
    final photo = context.read<FarmController>().photoFile(c);
    return ListTile(
      leading: photo == null ? null : CircleAvatar(radius: 24, backgroundImage: FileImage(photo)),
      onLongPress: () async {
        final w = await pickWard(context, current: c.ward);
        if (w != null && context.mounted) {
          await context.read<FarmController>().setWard(c.id!, w.isEmpty ? null : w);
        }
      },
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CattleScreen(cattleId: c.id!))),
      title: Row(
        children: [
          Flexible(
            child: Text(
              c.displayName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.name.trim().isEmpty ? Colors.black45 : null,
              ),
            ),
          ),
          if (c.tag != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(c.tag!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
      subtitle: note == null && c.ward == null
          ? null
          : Row(
              children: [
                if (c.ward != null) Padding(padding: const EdgeInsets.only(right: 8), child: WardChip(c.ward!)),
                if (note != null) Flexible(child: Text(note, style: const TextStyle(fontSize: 15))),
              ],
            ),
      trailing: StageChip(c.stage),
    );
  }
}
