import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cash.dart';
import '../utils/date_formatting.dart';
import '../widgets/common.dart';

const _green = Color(0xFF2E7D32);
const _red = Color(0xFFC62828);
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _monthLabel(String ym) => '${_months[int.parse(ym.substring(5, 7)) - 1]} ${ym.substring(0, 4)}';

/// The cash book: what came in (Received) and went out (Paid), like the
/// farm's Cash sheet, with the balance on top.
class CashScreen extends StatefulWidget {
  const CashScreen({super.key});

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  /// `yyyy-MM`, or null for every month.
  String? _month;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final farm = context.watch<FarmController>();
    final months = {for (final e in farm.cash) e.date.substring(0, 7)}.toList()..sort((a, b) => b.compareTo(a));
    if (_month != null && !months.contains(_month)) _month = null;
    final q = _search.trim().toLowerCase();
    final list = farm.cash.where((e) => (_month == null || e.date.startsWith(_month!)) && e.matches(q)).toList();
    final received = list.fold<double>(0, (t, e) => t + e.received);
    final paid = list.fold<double>(0, (t, e) => t + e.paid);
    final inHand = farm.cash.fold<double>(0, (t, e) => t + e.received - e.paid);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _Totals(balance: received - paid, received: received, paid: paid),
          if (_month != null || q.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Cash in hand (all months): ${rupees(inHand)}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _month,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Month', isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All months')),
                    for (final m in months) DropdownMenuItem(value: m, child: Text(_monthLabel(m))),
                  ],
                  onChanged: (v) => setState(() => _month = v),
                ),
              ),
              IconButton(
                tooltip: 'Import Cash sheet (CSV)',
                icon: const Icon(Icons.file_upload_outlined),
                onPressed: _import,
              ),
              IconButton(
                tooltip: 'Export (CSV for Sheets/Excel)',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: farm.cash.isEmpty
                    ? null
                    : () => shareFile(context, 'cash-${isoDate(today())}.csv', farm.exportCashCsv()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search Party/Particulars',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No entries', style: TextStyle(fontSize: 17))),
            ),
          for (final (i, e) in list.indexed) ...[
            if (i == 0 || list[i - 1].date != e.date) _DateHeader(e.date, list.where((x) => x.date == e.date)),
            _EntryRow(entry: e, onTap: () => _open(e)),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'cashAdd',
        onPressed: () => _open(null),
        icon: const Icon(Icons.add),
        label: const Text('Add', style: TextStyle(fontSize: 18)),
      ),
    );
  }

  void _open(CashEntry? e) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CashEntryScreen(entry: e)));

  Future<void> _import() async {
    final farm = context.read<FarmController>();
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['csv']);
      if (file == null || !mounted) return;
      final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      final added = await farm.importCashCsv(text);
      if (mounted) toast(context, 'Added $added cash entries');
    } catch (e) {
      if (mounted) toast(context, 'Import failed: $e');
    }
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.balance, required this.received, required this.paid});

  final double balance;
  final double received;
  final double paid;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, String value, Color fg, Color bg) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        color: bg,
        child: Column(
          children: [
            Text(label, style: TextStyle(fontSize: 13, color: fg)),
            FittedBox(
              child: Text(
                value,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          box('Bal', rupees(balance), Colors.black, const Color(0xFF93C47D)),
          box('Received', rupees(received), _green, const Color(0xFFE8F5E9)),
          box('Paid', rupees(paid), _red, const Color(0xFFFFEBEE)),
        ],
      ),
    );
  }
}

class _DateHeader extends StatelessWidget {
  const _DateHeader(this.date, this.entries);

  final String date;
  final Iterable<CashEntry> entries;

  @override
  Widget build(BuildContext context) {
    final net = entries.fold<double>(0, (t, e) => t + e.received - e.paid);
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final d = DateTime.parse(date);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${displayDate(date)}  ${days[d.weekday - 1]}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            '${net >= 0 ? '+' : ''}${rupees(net)}',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: net >= 0 ? _green : _red),
          ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.onTap});

  final CashEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 3),
    child: ListTile(
      onTap: onTap,
      title: Text(
        entry.party.isEmpty ? (entry.particulars.isEmpty ? '—' : entry.particulars) : entry.party,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      subtitle: entry.party.isEmpty || entry.particulars.isEmpty
          ? null
          : Text(entry.particulars, style: const TextStyle(fontSize: 15)),
      trailing: Text(
        rupees(entry.amount),
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: entry.isReceived ? _green : _red),
      ),
    ),
  );
}

/// Add or edit one cash line.
class CashEntryScreen extends StatefulWidget {
  const CashEntryScreen({this.entry, super.key});

  final CashEntry? entry;

  @override
  State<CashEntryScreen> createState() => _CashEntryScreenState();
}

class _CashEntryScreenState extends State<CashEntryScreen> {
  late bool _received = widget.entry?.isReceived ?? true;
  late String _date = widget.entry?.date ?? isoDate(today());
  late final _amount = TextEditingController(text: widget.entry == null ? '' : _plain(widget.entry!.amount));
  late final _party = TextEditingController(text: widget.entry?.party ?? '');
  late final _particulars = TextEditingController(text: widget.entry?.particulars ?? '');
  final _amountFocus = FocusNode();

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _amountFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final farm = context.read<FarmController>();
    final editing = widget.entry != null;
    const gap = SizedBox(height: 14);
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit entry' : 'Add cash entry')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<bool>(
            style: SegmentedButton.styleFrom(textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            segments: const [
              ButtonSegment(
                value: true,
                label: Text('Received'),
                icon: Icon(Icons.south_west, color: _green),
              ),
              ButtonSegment(
                value: false,
                label: Text('Paid'),
                icon: Icon(Icons.north_east, color: _red),
              ),
            ],
            selected: {_received},
            onSelectionChanged: (s) => setState(() => _received = s.first),
          ),
          gap,
          TextField(
            controller: _amount,
            focusNode: _amountFocus,
            autofocus: !editing,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: _received ? _green : _red),
            decoration: const InputDecoration(labelText: 'Amount (₹)'),
          ),
          gap,
          SuggestField(controller: _party, label: 'Party', options: farm.cashParties),
          gap,
          SuggestField(controller: _particulars, label: 'Particulars', options: farm.cashParticulars),
          gap,
          DateField(label: 'Date', value: _date, onChanged: (v) => setState(() => _date = v ?? _date)),
          const SizedBox(height: 22),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () => _save(again: false),
            child: const Text('Save', style: TextStyle(fontSize: 18)),
          ),
          if (!editing) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () => _save(again: true),
              child: const Text('Save & add another', style: TextStyle(fontSize: 17)),
            ),
          ],
          if (editing) ...[
            const SizedBox(height: 24),
            TextButton(
              onPressed: _delete,
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Delete entry'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _save({required bool again}) async {
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    if (amount <= 0) {
      toast(context, 'Enter the amount');
      return;
    }
    await context.read<FarmController>().saveCash(
      CashEntry(
        id: widget.entry?.id,
        date: _date,
        received: _received ? amount : 0,
        paid: _received ? 0 : amount,
        particulars: _particulars.text,
        party: _party.text,
      ),
    );
    if (!mounted) return;
    if (again) {
      // Same date and Received/Paid: just clear for the next line.
      toast(context, 'Saved');
      _amount.clear();
      _party.clear();
      _particulars.clear();
      _amountFocus.requestFocus();
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this entry?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<FarmController>().deleteCash(widget.entry!.id!);
    if (mounted) Navigator.pop(context);
  }
}
