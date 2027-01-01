import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../models.dart';
import '../scan/parse.dart';
import '../scan/scanner.dart';
import '../theme.dart';
import '../util.dart';

/// Reads a bank statement and adds the chosen rows to income and expenses.
class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key});

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _Row {
  final StatementEntry e;
  String category;
  bool selected;
  final bool duplicate;
  _Row(this.e, this.category, this.selected, this.duplicate);
}

class _StatementScreenState extends State<StatementScreen> {
  final List<_Row> _rows = [];

  String _key(String type, String date, double amount) => '$type|$date|${amount.toStringAsFixed(2)}';

  Future<void> _read() async {
    final result = await scan(context);
    if (result == null || !mounted) return;
    final entries = parseStatement(result.pages);
    if (entries.isEmpty) {
      toast(context, tr(context, 'stmt_none'));
      return;
    }
    final first = entries.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);
    // Count saved entries, so two equal payments on one day are both kept.
    final saved = <String, int>{};
    for (final r in await Db.txSince(isoDate(first))) {
      final k = _key(r['type'] as String, r['date'] as String, (r['amount'] as num).toDouble());
      saved[k] = (saved[k] ?? 0) + 1;
    }
    if (!mounted) return;
    setState(() {
      _rows.clear();
      for (final e in entries) {
        final k = _key(e.income ? 'income' : 'expense', isoDate(e.date), e.amount);
        final dup = (saved[k] ?? 0) > 0;
        if (dup) saved[k] = saved[k]! - 1;
        _rows.add(_Row(
          e,
          e.income ? guessIncomeCat(e.description) : guessExpenseCat(e.description),
          !dup,
          dup,
        ));
      }
    });
  }

  Future<void> _import() async {
    final done = tr(context, 'stmt_added');
    var n = 0;
    for (final r in _rows.where((r) => r.selected)) {
      await Db.saveTx({
        'type': r.e.income ? 'income' : 'expense',
        'amount': r.e.amount,
        'category': r.category,
        'note': r.e.description,
        'date': isoDate(r.e.date),
      });
      n++;
    }
    if (!mounted) return;
    toast(context, '$done: $n');
    Navigator.of(context).pop();
  }

  Future<void> _pickCategory(_Row r) async {
    final cats = r.e.income ? incomeCats : expenseCats;
    final c = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in cats)
              ListTile(
                leading: Icon(catIcon(c)),
                title: Text(tr(ctx, c)),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (c != null) setState(() => r.category = c);
  }

  void _flip(_Row r) {
    setState(() {
      r.e.income = !r.e.income;
      r.e.checked = true;
      r.category = r.e.income ? guessIncomeCat(r.e.description) : guessExpenseCat(r.e.description);
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = _rows.where((r) => r.selected).length;
    final unsure = _rows.where((r) => !r.e.checked).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'stmt_title')),
        actions: [
          if (_rows.isNotEmpty)
            IconButton(icon: const Icon(Icons.upload_file), onPressed: _read),
        ],
      ),
      bottomNavigationBar: _rows.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: count == 0 ? null : _import,
                  icon: const Icon(Icons.check),
                  label: Text('${tr(context, 'stmt_import')} ($count)'),
                ),
              ),
            ),
      body: _rows.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr(context, 'stmt_help'), textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _read,
                      icon: const Icon(Icons.upload_file),
                      label: Text(tr(context, 'stmt_choose')),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              children: [
                if (unsure > 0)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text('${tr(context, 'stmt_unsure')}: $unsure',
                        style: const TextStyle(color: Hw.amber)),
                  ),
                for (final r in _rows) _tile(r),
              ],
            ),
    );
  }

  Widget _tile(_Row r) {
    final e = r.e;
    final color = e.income ? incomeColor(context) : expenseColor(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: r.selected,
        onChanged: (v) => setState(() => r.selected = v == true),
        title: Text(e.description.isEmpty ? tr(context, r.category) : e.description,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(prettyDate(context, isoDate(e.date))),
            if (r.duplicate)
              Text(tr(context, 'stmt_duplicate'), style: const TextStyle(color: Hw.amber)),
            if (!e.checked)
              Text(tr(context, 'stmt_check'), style: const TextStyle(color: Hw.amber)),
            Wrap(
              spacing: 6,
              children: [
                ActionChip(
                  label: Text('${e.income ? '+' : '-'} ${money(e.amount)}',
                      style: TextStyle(color: color, fontWeight: FontWeight.bold)),
                  avatar: Icon(Icons.swap_vert, size: 16, color: color),
                  onPressed: () => _flip(r),
                ),
                ActionChip(
                  avatar: Icon(catIcon(r.category), size: 16),
                  label: Text(tr(context, r.category)),
                  onPressed: () => _pickCategory(r),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
