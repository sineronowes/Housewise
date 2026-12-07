import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../state.dart';
import '../util.dart';
import '../widgets.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<DbRow> _rows = [];
  Map<String, double> _catSums = {};
  Map<String, double> _budgets = {};
  double _income = 0;
  double _expense = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.txOfMonth(monthKey(_month));
    final budgets = await Db.budgets();
    double inc = 0;
    double exp = 0;
    final sums = <String, double>{};
    for (final r in rows) {
      final a = (r['amount'] as num).toDouble();
      if (r['type'] == 'income') {
        inc += a;
      } else {
        exp += a;
        final c = r['category'] as String;
        sums[c] = (sums[c] ?? 0) + a;
      }
    }
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _budgets = budgets;
      _catSums = sums;
      _income = inc;
      _expense = exp;
    });
  }

  void _shift(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  Future<void> _edit([DbRow? row]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => TxEditScreen(row: row)),
    );
    _load();
  }

  Future<void> _openBudgets() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const BudgetsScreen()),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sortedCats = _catSums.keys.toList()
      ..sort((a, b) => _catSums[b]!.compareTo(_catSums[a]!));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 't_money')),
        actions: [
          IconButton(
            tooltip: tr(context, 'budgets'),
            icon: const Icon(Icons.savings),
            onPressed: _openBudgets,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr(context, 'add')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shift(-1),
              ),
              Text(
                monthLabel(context, monthKey(_month)),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _shift(1),
              ),
            ],
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  resultRow(context, tr(context, 'income'), money(_income),
                      color: incomeColor(context)),
                  resultRow(context, tr(context, 'expense'), money(_expense),
                      color: expenseColor(context)),
                  const Divider(),
                  resultRow(context, tr(context, 'balance'),
                      money(_income - _expense),
                      big: true,
                      color: _income - _expense >= 0
                          ? incomeColor(context)
                          : expenseColor(context)),
                ],
              ),
            ),
          ),
          if (sortedCats.isNotEmpty) ...[
            sectionTitle(context, tr(context, 'by_category')),
            for (final c in sortedCats) _categoryBar(context, c, cs),
          ],
          sectionTitle(context, tr(context, 'transactions')),
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(tr(context, 'no_entries'))),
            ),
          for (final r in _rows) _txTile(context, r),
        ],
      ),
    );
  }

  Widget _categoryBar(BuildContext context, String cat, ColorScheme cs) {
    final sum = _catSums[cat]!;
    final limit = _budgets[cat];
    final double value;
    Color color = cs.primary;
    String trailing = money(sum);
    if (limit != null && limit > 0) {
      final ratio = sum / limit;
      value = ratio > 1 ? 1 : ratio;
      if (ratio >= 1) {
        color = expenseColor(context);
      } else if (ratio >= 0.8) {
        color = Colors.orange.shade800;
      }
      trailing = '${money(sum)} / ${money(limit)}';
    } else {
      value = _expense > 0 ? sum / _expense : 0.0;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(catIcon(cat), size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(tr(context, cat))),
              Text(trailing, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: value,
            color: color,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  Widget _txTile(BuildContext context, DbRow r) {
    final isIncome = r['type'] == 'income';
    final cat = r['category'] as String;
    final amount = (r['amount'] as num).toDouble();
    final note = (r['note'] as String?) ?? '';
    final date = prettyDate(context, r['date'] as String);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(child: Icon(catIcon(cat))),
        title: Text(tr(context, cat)),
        subtitle: Text(note.isEmpty ? date : '$date · $note'),
        trailing: Text(
          '${isIncome ? '+' : '-'} ${money(amount)}',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isIncome ? incomeColor(context) : expenseColor(context),
          ),
        ),
        onTap: () => _edit(r),
      ),
    );
  }
}

class TxEditScreen extends StatefulWidget {
  final DbRow? row;
  const TxEditScreen({super.key, this.row});

  @override
  State<TxEditScreen> createState() => _TxEditScreenState();
}

class _TxEditScreenState extends State<TxEditScreen> {
  String _type = 'expense';
  String _cat = 'food';
  DateTime _date = DateTime.now();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r != null) {
      _type = r['type'] as String;
      _cat = r['category'] as String;
      _date = DateTime.parse(r['date'] as String);
      _amount.text = fieldNum((r['amount'] as num).toDouble());
      _note.text = (r['note'] as String?) ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<String> get _cats => _type == 'income' ? incomeCats : expenseCats;

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final amount = parseNum(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = tr(context, 'enter_amount'));
      return;
    }
    final overMsg = '${tr(context, 'over_budget')}: ${tr(context, _cat)}';
    final nearMsg = '${tr(context, 'near_budget')}: ${tr(context, _cat)}';
    final row = <String, Object?>{
      'id': widget.row?['id'],
      'type': _type,
      'amount': amount,
      'category': _cat,
      'note': _note.text.trim(),
      'date': isoDate(_date),
    };
    await Db.saveTx(row);
    String? warning;
    if (_type == 'expense') {
      final budgets = await Db.budgets();
      final limit = budgets[_cat];
      if (limit != null && limit > 0) {
        final spent = await Db.expenseSum(_cat, monthKey(_date));
        if (spent >= limit) {
          warning = overMsg;
        } else if (spent >= limit * 0.8) {
          warning = nearMsg;
        }
      }
    }
    if (!mounted) return;
    if (warning != null) toast(context, warning);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final id = widget.row?['id'];
    if (id == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteTx(id as int);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.row == null ? tr(context, 'add') : tr(context, 'edit')),
        actions: [
          if (widget.row != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment<String>(
                  value: 'expense', label: Text(tr(context, 'expense'))),
              ButtonSegment<String>(
                  value: 'income', label: Text(tr(context, 'income'))),
            ],
            selected: {_type},
            onSelectionChanged: (s) {
              setState(() {
                _type = s.first;
                if (!_cats.contains(_cat)) _cat = _cats.first;
              });
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: widget.row == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 22),
            decoration: InputDecoration(
              labelText: tr(context, 'amount'),
              prefixText: '${app.currencySymbol} ',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          sectionTitle(context, tr(context, 'category')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _cats)
                ChoiceChip(
                  avatar: Icon(catIcon(c), size: 18),
                  label: Text(tr(context, c)),
                  selected: _cat == c,
                  onSelected: (_) => setState(() => _cat = c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(prettyDate(context, isoDate(_date))),
            trailing: const Icon(Icons.edit_calendar),
            onTap: _pickDate,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: tr(context, 'note'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(tr(context, 'save')),
          ),
        ],
      ),
    );
  }
}

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  Map<String, double> _b = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await Db.budgets();
    if (!mounted) return;
    setState(() => _b = b);
  }

  Future<void> _edit(String cat) async {
    final ctl = TextEditingController(
        text: _b[cat] == null ? '' : fieldNum(_b[cat]!));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, cat)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: tr(ctx, 'monthly_limit'),
            prefixText: '${app.currencySymbol} ',
            helperText: tr(ctx, 'empty_removes'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'save')),
          ),
        ],
      ),
    );
    final value = parseNum(ctl.text) ?? 0;
    ctl.dispose();
    if (ok != true) return;
    await Db.setBudget(cat, value);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'budgets'))),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr(context, 'budget_help')),
          ),
          for (final c in expenseCats)
            ListTile(
              leading: Icon(catIcon(c)),
              title: Text(tr(context, c)),
              trailing: Text(
                _b[c] == null ? tr(context, 'not_set') : money(_b[c]!),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => _edit(c),
            ),
        ],
      ),
    );
  }
}
