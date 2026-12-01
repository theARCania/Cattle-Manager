import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/cattle_csv.dart';
import '../data/farm_controller.dart';

class DataManagementScreen extends StatelessWidget {
  const DataManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Text(
          'Offline data tools',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Your records stay on this device unless you export or share them.',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(child: Icon(Icons.pets)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${controller.cattle.length} cattle records',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${controller.cattle.where((animal) => animal.isActive).length} active animals',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _DataAction(
          icon: Icons.upload_file,
          title: 'Import CSV / Excel',
          subtitle: 'Import or update animals from a normalized spreadsheet.',
          onTap: () => _importFile(context),
        ),
        _DataAction(
          icon: Icons.table_view_outlined,
          title: 'Export spreadsheet',
          subtitle: 'Share a multi-sheet Excel workbook or cattle CSV.',
          onTap: () => _chooseSpreadsheetExport(context),
        ),
        _DataAction(
          icon: Icons.backup_outlined,
          title: 'Create JSON backup',
          subtitle: 'Export all local records for later restore.',
          onTap: () => _exportBackup(context),
        ),
        _DataAction(
          icon: Icons.settings_backup_restore,
          title: 'Restore JSON backup',
          subtitle: 'Replace this device’s local database from a backup file.',
          onTap: () => _restoreBackup(context),
        ),
        const SizedBox(height: 18),
        Text(
          'Sample data & reset',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _loadSamples(context),
          icon: const Icon(Icons.science_outlined),
          label: const Text('Load sample Gir & Suvarna Kapila animals'),
        ),
        TextButton.icon(
          onPressed: () => _clearAll(context),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Clear all local records'),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
        ),
        const SizedBox(height: 4),
        const Text(
          'The initial herd loaded from the supplied CSV remains available only until you clear it. Sample data is added separately.',
          style: TextStyle(color: Colors.black54, fontSize: 12),
        ),
      ],
    );
  }

  Future<void> _importFile(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx'],
      );
      if (file == null || !context.mounted) return;
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      final extension =
          (file.extension ?? p.extension(file.name).replaceFirst('.', ''))
              .toLowerCase();
      late final int count;
      if (extension == 'csv') {
        count = await context.read<FarmController>().importCsv(
          utf8.decode(bytes),
        );
      } else if (extension == 'xlsx') {
        count = await context.read<FarmController>().importRecords(
          _parseExcel(bytes),
        );
      } else {
        throw FormatException('Unsupported spreadsheet type: $extension');
      }
      if (context.mounted) {
        _message(context, 'Imported or updated $count animal records.');
      }
    } catch (error) {
      if (context.mounted) _message(context, 'Import failed: $error');
    }
  }

  List<Map<String, Object?>> _parseExcel(List<int> bytes) {
    final workbook = Excel.decodeBytes(bytes);
    final preferred = workbook.tables.entries.where(
      (entry) => entry.key.toLowerCase().contains('complete cattle'),
    );
    final sheet = preferred.isNotEmpty
        ? preferred.first.value
        : workbook.tables.values.firstOrNull;
    if (sheet == null || sheet.rows.isEmpty) {
      throw const FormatException('The Excel file has no worksheet rows.');
    }
    final rows = sheet.rows
        .map((row) => row.map((cell) => _cellText(cell?.value)).toList())
        .toList();
    return CattleCsv.parse(csv.encode(rows));
  }

  String _cellText(CellValue? value) => switch (value) {
    null => '',
    TextCellValue(value: final text) => text.text ?? '',
    IntCellValue(value: final number) => number.toString(),
    DoubleCellValue(value: final number) => number.toString(),
    DateCellValue(year: final year, month: final month, day: final day) =>
      DateFormat('yyyy-MM-dd').format(DateTime(year, month, day)),
    BoolCellValue(value: final flag) => flag.toString(),
    FormulaCellValue(formula: final formula) => formula,
    _ => value.toString(),
  };

  Future<void> _chooseSpreadsheetExport(BuildContext context) async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.table_view),
              title: const Text('Excel workbook (.xlsx)'),
              onTap: () => Navigator.pop(context, 'xlsx'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Cattle registry (.csv)'),
              onTap: () => Navigator.pop(context, 'csv'),
            ),
          ],
        ),
      ),
    );
    if (type == null || !context.mounted) return;
    try {
      if (type == 'xlsx') {
        await _exportWorkbook(context);
      } else {
        await _exportCattleCsv(context);
      }
    } catch (error) {
      if (context.mounted) _message(context, 'Export failed: $error');
    }
  }

  Future<void> _exportWorkbook(BuildContext context) async {
    final controller = context.read<FarmController>();
    final tables = await controller.database.exportTables();
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Summary');
    final summary = workbook['Summary'];
    summary.appendRow([
      TextCellValue('Cattle Manager report'),
      TextCellValue(DateFormat('dd/MM/yyyy').format(DateTime.now())),
    ]);
    summary.appendRow([
      TextCellValue('Total animals'),
      IntCellValue(tables['cattle']!.length),
    ]);
    summary.appendRow([
      TextCellValue('Active herd'),
      IntCellValue(controller.cattle.where((animal) => animal.isActive).length),
    ]);
    _appendSheet(workbook, 'Complete Cattle Data', tables['cattle']!);
    _appendSheet(workbook, 'Breeding', tables['breeding_records']!);
    _appendSheet(workbook, 'Milking', tables['milking_logs']!);
    _appendSheet(workbook, 'Medical Records', tables['medical_records']!);
    _appendSheet(
      workbook,
      'Sold',
      tables['cattle']!.where((row) => row['life_stage'] == 'Sold').toList(),
    );
    final bytes = workbook.encode();
    if (bytes == null) throw StateError('Excel workbook could not be encoded.');
    if (!context.mounted) return;
    await _shareBytes(context, 'cattle_manager_report.xlsx', bytes);
  }

  void _appendSheet(
    Excel workbook,
    String name,
    List<Map<String, Object?>> rows,
  ) {
    final sheet = workbook[name];
    final columns = rows.isEmpty ? const <String>[] : rows.first.keys.toList();
    if (columns.isEmpty) {
      sheet.appendRow([TextCellValue('No records')]);
      return;
    }
    sheet.appendRow(columns.map((column) => TextCellValue(column)).toList());
    for (final row in rows) {
      sheet.appendRow(
        columns
            .map((column) => TextCellValue(row[column]?.toString() ?? ''))
            .toList(),
      );
    }
  }

  Future<void> _exportCattleCsv(BuildContext context) async {
    final rows = await context.read<FarmController>().database.exportTables();
    final cattle = rows['cattle']!;
    if (cattle.isEmpty) {
      throw StateError('There are no cattle records to export.');
    }
    final columns = cattle.first.keys.toList();
    final contents = csv.encode([
      columns,
      ...cattle.map(
        (row) => columns.map((column) => row[column] ?? '').toList(),
      ),
    ]);
    if (!context.mounted) return;
    await _shareBytes(
      context,
      'cattle_manager_cattle.csv',
      utf8.encode(contents),
    );
  }

  Future<void> _exportBackup(BuildContext context) async {
    try {
      final controller = context.read<FarmController>();
      final contents = await controller.createJsonBackup();
      if (!context.mounted) return;
      await _shareBytes(
        context,
        'cattle_manager_backup.json',
        utf8.encode(contents),
      );
    } catch (error) {
      if (context.mounted) _message(context, 'Backup failed: $error');
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null || !context.mounted) return;
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace local data?'),
          content: const Text(
            'Restoring this backup replaces all cattle, breeding, milking, and medical records currently on this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore backup'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      await context.read<FarmController>().restoreJsonBackup(
        utf8.decode(bytes),
      );
      if (context.mounted) _message(context, 'Backup restored.');
    } catch (error) {
      if (context.mounted) _message(context, 'Restore failed: $error');
    }
  }

  Future<void> _loadSamples(BuildContext context) async {
    try {
      await context.read<FarmController>().loadSampleHerd();
      if (context.mounted) _message(context, 'Sample animals added.');
    } catch (error) {
      if (context.mounted) {
        _message(context, 'Could not add sample animals: $error');
      }
    }
  }

  Future<void> _clearAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all local records?'),
        content: const Text(
          'This permanently removes all cattle, breeding, milking, and medical records from this device. Export a backup first if you may need them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear records'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<FarmController>().clearAllData();
      if (context.mounted) _message(context, 'All local records cleared.');
    } catch (error) {
      if (context.mounted) _message(context, 'Could not clear data: $error');
    }
  }

  Future<void> _shareBytes(
    BuildContext context,
    String fileName,
    List<int> bytes,
  ) async {
    final directory = await getTemporaryDirectory();
    final path = p.join(directory.path, fileName);
    await File(path).writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(title: fileName, files: [XFile(path)]),
    );
    if (context.mounted) _message(context, 'File ready to share or save.');
  }

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DataAction extends StatelessWidget {
  const _DataAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: Icon(icon),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
    ),
  );
}
