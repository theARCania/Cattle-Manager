import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/farm_controller.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';
import 'cattle_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    Widget tile(IconData icon, String text, VoidCallback onTap) => Card(
      child: ListTile(
        leading: Icon(icon, size: 28),
        title: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        onTap: onTap,
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        tile(Icons.sell_outlined, 'Sold cattle (${farm.sold.length})', () {
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SoldScreen()));
        }),
        const SizedBox(height: 8),
        tile(Icons.backup_outlined, 'Save backup', () => _backup(context)),
        const SizedBox(height: 8),
        tile(Icons.restore, 'Restore backup', () => _restore(context)),
        const SizedBox(height: 8),
        tile(Icons.table_view_outlined, 'Export herd (CSV for Sheets/Excel)', () => _exportCsv(context)),
        const SizedBox(height: 8),
        tile(
          Icons.settings_outlined,
          'Next due: Deworming ${farm.dewormDays} days, Vaccination ${farm.vaccineDays} days',
          () => _dueSettings(context),
        ),
      ],
    );
  }

  /// How far ahead "Next due" is auto-filled for deworming and vaccination.
  Future<void> _dueSettings(BuildContext context) async {
    final farm = context.read<FarmController>();
    final deworm = TextEditingController(text: '${farm.dewormDays}');
    final vaccine = TextEditingController(text: '${farm.vaccineDays}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Next due (days after)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: deworm,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Deworming (days)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: vaccine,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Vaccination (days)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final d = int.tryParse(deworm.text.trim());
    final v = int.tryParse(vaccine.text.trim());
    if (d == null || v == null || d <= 0 || v <= 0) {
      if (context.mounted) toast(context, 'Enter whole numbers of days');
      return;
    }
    await farm.setNextDueDays(deworm: d, vaccine: v);
  }

  /// Phone: share sheet (WhatsApp, Drive…). Laptop: a normal "Save as" dialog.
  Future<void> _share(BuildContext context, String name, String text) async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final saved = await FilePicker.saveFile(fileName: name, bytes: utf8.encode(text));
      if (saved != null && context.mounted) toast(context, 'Saved $name');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, name);
    await File(path).writeAsString(text, flush: true);
    await SharePlus.instance.share(ShareParams(title: name, files: [XFile(path)]));
  }

  Future<void> _backup(BuildContext context) async {
    try {
      final json = await context.read<FarmController>().backupJson();
      if (!context.mounted) return;
      await _share(context, 'cattle-backup-${isoDate(today())}.json', json);
    } catch (e) {
      if (context.mounted) toast(context, 'Backup failed: $e');
    }
  }

  Future<void> _exportCsv(BuildContext context) async {
    try {
      await _share(context, 'herd-${isoDate(today())}.csv', context.read<FarmController>().exportCsv());
    } catch (e) {
      if (context.mounted) toast(context, 'Export failed: $e');
    }
  }

  Future<void> _restore(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['json']);
      if (file == null || !context.mounted) return;
      final text = utf8.decode(await file.readAsBytes());
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore backup?'),
          content: const Text('Everything on this phone is replaced with the backup.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restore')),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      await context.read<FarmController>().restoreJson(text);
      if (context.mounted) toast(context, 'Backup restored');
    } catch (e) {
      if (context.mounted) toast(context, 'Restore failed: $e');
    }
  }
}

class SoldScreen extends StatelessWidget {
  const SoldScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sold = context.watch<FarmController>().sold;
    return Scaffold(
      appBar: AppBar(title: Text('Sold cattle (${sold.length})')),
      body: sold.isEmpty
          ? const Center(child: Text('No sold cattle', style: TextStyle(fontSize: 17)))
          : ListView.separated(
              itemCount: sold.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final c = sold[i];
                return ListTile(
                  title: Text(
                    '${c.displayName}${c.tag == null ? '' : '  ${c.tag}'}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${c.stage}${c.soldNote == null ? '' : ' · ${c.soldNote}'}',
                    style: const TextStyle(fontSize: 15),
                  ),
                  trailing: Text(displayDate(c.soldDate), style: const TextStyle(fontSize: 17)),
                  onTap: () =>
                      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CattleScreen(cattleId: c.id!))),
                );
              },
            ),
    );
  }
}
