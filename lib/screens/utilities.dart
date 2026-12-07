import 'dart:convert';

import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../state.dart';
import '../util.dart';
import '../widgets.dart';
import 'meters.dart';

String billStatus(DbRow r) {
  if ((r['paid'] as num).toInt() == 1) return 'paid';
  final due = r['due'] as String?;
  if (due == null) return 'unpaid';
  final today = isoDate(DateTime.now());
  if (due.compareTo(today) < 0) return 'overdue';
  final soon = isoDate(DateTime.now().add(const Duration(days: 7)));
  if (due.compareTo(soon) <= 0) return 'due_soon';
  return 'unpaid';
}

/// Utility log: bills on one tab, meter readings on the other.
class UtilitiesScreen extends StatelessWidget {
  final int initialTab;
  const UtilitiesScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr(context, 't_utils')),
          actions: [
            IconButton(
              tooltip: tr(context, 'estimator'),
              icon: const Icon(Icons.calculate),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EstimatorScreen()),
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(icon: const Icon(Icons.receipt_long), text: tr(context, 'bills')),
              Tab(icon: const Icon(Icons.speed), text: tr(context, 'meters')),
            ],
          ),
        ),
        body: const TabBarView(children: [BillsTab(), MetersTab()]),
      ),
    );
  }
}

class BillsTab extends StatefulWidget {
  const BillsTab({super.key});

  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  String? _type;
  List<DbRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.bills(_type);
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  Future<void> _edit([DbRow? row]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BillEditScreen(row: row, initialType: _type),
      ),
    );
    _load();
  }

  double? _change(int i) {
    final r = _rows[i];
    for (var j = i + 1; j < _rows.length; j++) {
      if (_rows[j]['type'] == r['type']) {
        final prev = (_rows[j]['amount'] as num).toDouble();
        if (prev <= 0) return null;
        return ((r['amount'] as num).toDouble() - prev) / prev * 100;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final recent = _rows.take(6).toList().reversed.toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr(context, 'add_bill')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(tr(context, 'all')),
                    selected: _type == null,
                    onSelected: (_) {
                      setState(() => _type = null);
                      _load();
                    },
                  ),
                ),
                for (final t in utilityTypes)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: Icon(utilIcon(t), size: 18),
                      label: Text(tr(context, t)),
                      selected: _type == t,
                      onSelected: (_) {
                        setState(() => _type = t);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_type != null && recent.length >= 2) ...[
            sectionTitle(context, tr(context, 'comparison')),
            SimpleBars(
              labels: [
                for (final r in recent)
                  tr(context, 'm${int.parse((r['month'] as String).substring(5, 7))}'),
              ],
              values: [
                for (final r in recent) (r['amount'] as num).toDouble(),
              ],
            ),
          ],
          sectionTitle(context, tr(context, 'bills')),
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(tr(context, 'no_entries'))),
            ),
          for (var i = 0; i < _rows.length; i++) _billTile(context, i),
        ],
      ),
    );
  }

  Widget _billTile(BuildContext context, int i) {
    final r = _rows[i];
    final type = r['type'] as String;
    final status = billStatus(r);
    final units = (r['units'] as num?)?.toDouble();
    final due = r['due'] as String?;
    final change = _change(i);
    final lines = <String>[];
    if (units != null) lines.add('${plainNum(units)} ${tr(context, 'units')}');
    if (due != null) lines.add('${tr(context, 'due')}: ${prettyDate(context, due)}');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        isThreeLine: true,
        leading: CircleAvatar(child: Icon(utilIcon(type))),
        title: Text('${tr(context, type)} · ${monthLabel(context, r['month'] as String)}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lines.isNotEmpty) Text(lines.join(' · ')),
            if (change != null)
              Text(
                '${change >= 0 ? '▲' : '▼'} ${change.abs().toStringAsFixed(0)}% ${tr(context, 'vs_prev')}',
                style: TextStyle(
                  color: change > 0 ? expenseColor(context) : incomeColor(context),
                ),
              ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(money((r['amount'] as num).toDouble()),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(
              tr(context, status),
              style: TextStyle(color: statusColor(context, status), fontSize: 12),
            ),
          ],
        ),
        onTap: () => _edit(r),
      ),
    );
  }
}

class BillEditScreen extends StatefulWidget {
  final DbRow? row;
  final String? initialType;
  const BillEditScreen({super.key, this.row, this.initialType});

  @override
  State<BillEditScreen> createState() => _BillEditScreenState();
}

class _BillEditScreenState extends State<BillEditScreen> {
  String _type = 'electricity';
  DateTime _monthDate = DateTime.now();
  DateTime? _due;
  bool _paid = false;
  final _units = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    if (r == null) {
      _type = widget.initialType ?? 'electricity';
    } else {
      _type = r['type'] as String;
      final m = r['month'] as String;
      _monthDate = DateTime(int.parse(m.substring(0, 4)), int.parse(m.substring(5, 7)));
      final d = r['due'] as String?;
      _due = d == null ? null : DateTime.parse(d);
      _paid = (r['paid'] as num).toInt() == 1;
      final u = (r['units'] as num?)?.toDouble();
      _units.text = u == null ? '' : fieldNum(u);
      _amount.text = fieldNum((r['amount'] as num).toDouble());
      _note.text = (r['note'] as String?) ?? '';
    }
  }

  @override
  void dispose() {
    _units.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickMonth() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _monthDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _monthDate = d);
  }

  Future<void> _pickDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _due = d);
  }

  Future<void> _save() async {
    final amount = parseNum(_amount.text);
    if (amount == null || amount < 0) {
      setState(() => _error = tr(context, 'enter_amount'));
      return;
    }
    await Db.saveBill({
      'id': widget.row?['id'],
      'type': _type,
      'month': monthKey(_monthDate),
      'units': parseNum(_units.text),
      'amount': amount,
      'due': _due == null ? null : isoDate(_due!),
      'paid': _paid ? 1 : 0,
      'note': _note.text.trim(),
    });
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final id = widget.row?['id'];
    if (id == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteBill(id as int);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.row == null ? tr(context, 'add_bill') : tr(context, 'edit')),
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in utilityTypes)
                ChoiceChip(
                  avatar: Icon(utilIcon(t), size: 18),
                  label: Text(tr(context, t)),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month),
            title: Text(tr(context, 'bill_month')),
            subtitle: Text(monthLabel(context, monthKey(_monthDate))),
            onTap: _pickMonth,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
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
          const SizedBox(height: 12),
          TextField(
            controller: _units,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: tr(context, 'units_used'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(tr(context, 'due_date')),
            subtitle: Text(_due == null ? tr(context, 'not_set') : prettyDate(context, isoDate(_due!))),
            trailing: _due == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _due = null),
                  ),
            onTap: _pickDue,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr(context, 'paid')),
            value: _paid,
            onChanged: (v) => setState(() => _paid = v),
          ),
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

const List<Slab> _defaultSlabs = [
  Slab(100, 10),
  Slab(200, 15),
  Slab(300, 20),
  Slab(null, 30),
];

class _SlabRow {
  final TextEditingController upTo;
  final TextEditingController rate;
  _SlabRow(String u, String r)
      : upTo = TextEditingController(text: u),
        rate = TextEditingController(text: r);

  void dispose() {
    upTo.dispose();
    rate.dispose();
  }
}

/// Estimates a bill from slab rates. Rates are editable because tariffs change.
class EstimatorScreen extends StatefulWidget {
  const EstimatorScreen({super.key});

  @override
  State<EstimatorScreen> createState() => _EstimatorScreenState();
}

class _EstimatorScreenState extends State<EstimatorScreen> {
  String _type = 'electricity';
  List<_SlabRow> _slabs = [];
  final _units = TextEditingController();
  final _fixed = TextEditingController();
  final _tax = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadType();
  }

  @override
  void dispose() {
    for (final s in _slabs) {
      s.dispose();
    }
    _units.dispose();
    _fixed.dispose();
    _tax.dispose();
    super.dispose();
  }

  void _loadType() {
    for (final s in _slabs) {
      s.dispose();
    }
    final raw = app.prefs.getString('slabs_$_type');
    List<Slab> slabs = _defaultSlabs;
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        slabs = [
          for (final e in list)
            Slab(((e as List<dynamic>)[0] as num?)?.toDouble(), (e[1] as num).toDouble()),
        ];
      } catch (_) {
        slabs = _defaultSlabs;
      }
    }
    _slabs = [
      for (final s in slabs)
        _SlabRow(s.upTo == null ? '' : fieldNum(s.upTo!), fieldNum(s.rate)),
    ];
    final fixed = app.prefs.getDouble('fixed_$_type') ?? 0;
    final tax = app.prefs.getDouble('tax_$_type') ?? 0;
    _fixed.text = fixed == 0 ? '' : fieldNum(fixed);
    _tax.text = tax == 0 ? '' : fieldNum(tax);
  }

  List<Slab> _currentSlabs() => [
        for (final r in _slabs) Slab(parseNum(r.upTo.text), parseNum(r.rate.text) ?? 0),
      ];

  Future<void> _saveRates() async {
    final slabs = _currentSlabs();
    await app.prefs.setString(
      'slabs_$_type',
      jsonEncode([
        for (final s in slabs) [s.upTo, s.rate],
      ]),
    );
    await app.prefs.setDouble('fixed_$_type', parseNum(_fixed.text) ?? 0);
    await app.prefs.setDouble('tax_$_type', parseNum(_tax.text) ?? 0);
    if (!mounted) return;
    toast(context, tr(context, 'saved'));
  }

  Widget _field(TextEditingController c, String label, {String? hint}) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final units = parseNum(_units.text) ?? 0;
    final est = estimateBill(
      units,
      _currentSlabs(),
      parseNum(_fixed.text) ?? 0,
      parseNum(_tax.text) ?? 0,
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'estimator'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final t in const ['electricity', 'gas', 'water'])
                ChoiceChip(
                  avatar: Icon(utilIcon(t), size: 18),
                  label: Text(tr(context, t)),
                  selected: _type == t,
                  onSelected: (_) {
                    setState(() {
                      _type = t;
                      _loadType();
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr(context, 'slab_notice')),
            ),
          ),
          const SizedBox(height: 12),
          numField(_units, tr(context, 'units_used'), () => setState(() {})),
          resultCard(context, [
            resultRow(context, tr(context, 'energy_charges'), money(est.energy)),
            resultRow(context, tr(context, 'fixed_charges'), money(est.fixed)),
            resultRow(context, tr(context, 'tax'), money(est.tax)),
            const Divider(),
            resultRow(context, tr(context, 'estimated_bill'), money(est.total), big: true),
          ]),
          sectionTitle(context, tr(context, 'slab_rates')),
          Text(tr(context, 'slab_help')),
          const SizedBox(height: 8),
          for (var i = 0; i < _slabs.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: _field(_slabs[i].upTo, tr(context, 'up_to_units'),
                        hint: tr(context, 'no_limit')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_slabs[i].rate, tr(context, 'rate_per_unit'))),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _slabs.length <= 1
                        ? null
                        : () {
                            setState(() {
                              _slabs[i].dispose();
                              _slabs.removeAt(i);
                            });
                          },
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _slabs.add(_SlabRow('', ''))),
            icon: const Icon(Icons.add),
            label: Text(tr(context, 'add_slab')),
          ),
          const SizedBox(height: 8),
          _field(_fixed, tr(context, 'fixed_charges')),
          const SizedBox(height: 12),
          _field(_tax, tr(context, 'tax_percent')),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saveRates,
            icon: const Icon(Icons.save),
            label: Text(tr(context, 'save_rates')),
          ),
        ],
      ),
    );
  }
}
