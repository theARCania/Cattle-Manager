import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/stages.dart';
import '../utils/date_formatting.dart';
import 'cattle_screen.dart';
import 'herd_screen.dart';

const _groupGreen = Color(0xFFB7D7A8);
const _border = Color(0xFF9E9E9E);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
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
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: w == wards.last ? 0 : 8),
                  child: Card(
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(w.label)),
                            body: HerdScreen(ward: w.key),
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                        child: Column(
                          children: [
                            Text(
                              '${farm.wardCount(w.key)}',
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: w.color),
                            ),
                            Text(w.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (farm.reminders.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('Coming up', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final r in farm.reminders)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${r.what} · ${r.label}', style: const TextStyle(fontSize: 16)),
              trailing: Text(
                displayDate(r.date),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: r.overdue ? const Color(0xFFC62828) : null,
                ),
              ),
              onTap: () =>
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CattleScreen(cattleId: r.cattleId))),
            ),
        ],
      ],
    );
  }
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
