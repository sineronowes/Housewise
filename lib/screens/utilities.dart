import 'dart:convert';

import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'energy.dart';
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

/// Deep colour of each bill type.
Color billColor(String t) {
  switch (t) {
    case 'electricity':
      return const Color(0xFFF59E0B);
    case 'gas':
      return const Color(0xFFEF4444);
    case 'water':
      return const Color(0xFF2563EB);
    case 'internet':
      return const Color(0xFF0891B2);
    case 'phone':
      return const Color(0xFF7C3AED);
    default:
      return const Color(0xFF64748B);
  }
}

Color _billStatusColor(String s) {
  switch (s) {
    case 'paid':
      return const Color(0xFF22C55E);
    case 'overdue':
      return const Color(0xFFFF5A5F);
    case 'due_soon':
      return const Color(0xFFFFA726);
    default:
      return const Color(0xFF9AA8C4);
  }
}

/// Utility log: bills on one tab, meter readings on the other.
class UtilitiesScreen extends StatefulWidget {
  final int initialTab;
  const UtilitiesScreen({super.key, this.initialTab = 0});

  @override
  State<UtilitiesScreen> createState() => _UtilitiesScreenState();
}

class _UtilitiesScreenState extends State<UtilitiesScreen> {
  int _version = 0; // reloads the tabs after a scanned reading

  Future<void> _scanReading() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ReadingEditScreen(autoScan: true)),
    );
    if (mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: GradientText(
                        tr(context, 't_utils').toUpperCase(),
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 24,
                          letterSpacing: app.lang == 'en' ? 1.5 : 0,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: tr(context, 'read_meter'),
                      style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF14325A)),
                      icon: const Icon(Icons.document_scanner, color: Hw.cyan),
                      onPressed: _scanReading,
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: tr(context, 'estimator'),
                      style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF14325A)),
                      icon: const Icon(Icons.calculate, color: Hw.cyan),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const EstimatorScreen()),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                      colors: [Color(0xFF0E1D3A), Color(0xFF0A1226)]),
                  border: Border.all(color: Hw.cyan.withAlpha(70)),
                ),
                child: TabBar(
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  splashBorderRadius: BorderRadius.circular(14),
                  labelColor: Colors.white,
                  unselectedLabelColor: Hw.muted,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  indicator: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                        colors: [Color(0xFF1D4ED8), Color(0xFF0891B2)]),
                    boxShadow: [
                      BoxShadow(
                          color: const Color(0xFF0891B2).withAlpha(120),
                          blurRadius: 10,
                          offset: const Offset(0, 3)),
                    ],
                  ),
                  tabs: [
                    _tabLabel(Icons.receipt_long, tr(context, 'bills')),
                    _tabLabel(Icons.speed, tr(context, 'meters')),
                    _tabLabel(Icons.insights, tr(context, 'nrg_energy')),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  key: ValueKey(_version),
                  children: const [BillsTab(), MetersTab(), EnergyTab()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Tab _tabLabel(IconData i, String t) => Tab(
      height: 40,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(i, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );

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
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 96),
        children: [
          _summaryCard(context),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(context, null, Icons.apps, tr(context, 'all'), Hw.cyan),
                for (final t in utilityTypes)
                  _chip(context, t, utilIcon(t), tr(context, t), billColor(t)),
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

  Widget _chip(BuildContext context, String? t, IconData icon, String label, Color c) {
    final on = _type == t;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: GestureDetector(
        onTap: () {
          setState(() => _type = t);
          _load();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: on
                ? LinearGradient(colors: [Color.lerp(c, Colors.white, 0.15)!, c])
                : null,
            color: on ? null : c.withAlpha(34),
            border: Border.all(color: on ? Colors.white54 : c.withAlpha(150)),
            boxShadow: on
                ? [BoxShadow(color: c.withAlpha(110), blurRadius: 10, offset: const Offset(0, 3))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: on ? Colors.white : c),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      color: on ? Colors.white : Color.lerp(c, Colors.white, 0.5),
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(BuildContext context) {
    var unpaid = 0.0, total = 0.0;
    var open = 0;
    for (final r in _rows) {
      final a = (r['amount'] as num).toDouble();
      total += a;
      if ((r['paid'] as num).toInt() != 1) {
        unpaid += a;
        open++;
      }
    }
    final c = _type == null ? const Color(0xFF1D4ED8) : billColor(_type!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(c, Colors.black, 0.15)!, Color.lerp(c, Colors.black, 0.7)!],
        ),
        border: Border.all(color: Colors.white.withAlpha(40)),
        boxShadow: [BoxShadow(color: c.withAlpha(90), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(context, 'unpaid'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 2),
                Text(money(unpaid),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                Text('$open / ${_rows.length}',
                    style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(tr(context, 'total'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Text(money(total),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _billTile(BuildContext context, int i) {
    final r = _rows[i];
    final type = r['type'] as String;
    final status = billStatus(r);
    final c = billColor(type);
    final sc = _billStatusColor(status);
    final units = (r['units'] as num?)?.toDouble();
    final due = r['due'] as String?;
    final change = _change(i);
    final lines = <String>[];
    if (units != null) lines.add('${plainNum(units)} ${tr(context, 'units')}');
    if (due != null) lines.add('${tr(context, 'due')}: ${prettyDate(context, due)}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _edit(r),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(c.withAlpha(70), const Color(0xFF0B1424)),
                  Color.alphaBlend(c.withAlpha(22), const Color(0xFF070D1A)),
                ],
              ),
              border: Border.all(color: c.withAlpha(150)),
              boxShadow: [
                BoxShadow(color: c.withAlpha(50), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Container(
                    width: 6,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: const BorderRadiusDirectional.horizontal(
                          start: Radius.circular(18)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color.lerp(c, Colors.white, 0.25)!, c],
                        ),
                        boxShadow: [
                          BoxShadow(color: c.withAlpha(110), blurRadius: 8, offset: const Offset(0, 3)),
                        ],
                      ),
                      child: Icon(utilIcon(type), color: Colors.white, size: 24),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr(context, type),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16)),
                          Text(monthLabel(context, r['month'] as String),
                              style: TextStyle(
                                  color: Color.lerp(c, Colors.white, 0.6), fontSize: 12.5)),
                          if (lines.isNotEmpty)
                            Text(lines.join(' · '),
                                style: const TextStyle(color: Hw.muted, fontSize: 11.5)),
                          if (change != null)
                            Text(
                              '${change >= 0 ? '▲' : '▼'} ${change.abs().toStringAsFixed(0)}% ${tr(context, 'vs_prev')}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: change > 0
                                    ? const Color(0xFFFF7A7A)
                                    : const Color(0xFF4ADE80),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12, start: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(money((r['amount'] as num).toDouble()),
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: sc.withAlpha(40),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: sc),
                          ),
                          child: Text(tr(context, status),
                              style: TextStyle(
                                  color: sc, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
