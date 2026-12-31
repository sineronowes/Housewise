import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db.dart';
import '../deliver.dart';
import '../energy_logic.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import 'meters.dart';

const String _cfgKey = 'energy_cfg';

Map<int, EnergyCfg> _loadCfg() {
  final out = <int, EnergyCfg>{};
  try {
    final raw = app.prefs.getString(_cfgKey);
    if (raw == null || raw.isEmpty) return out;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    m.forEach((k, v) {
      final id = int.tryParse(k);
      if (id != null && v is Map<String, dynamic>) out[id] = EnergyCfg.fromJson(v);
    });
  } catch (_) {}
  return out;
}

Future<void> _saveCfg(Map<int, EnergyCfg> cfg) async {
  final m = <String, dynamic>{for (final e in cfg.entries) '${e.key}': e.value.toJson()};
  await app.prefs.setString(_cfgKey, jsonEncode(m));
}

class _Sel {
  final int id;
  final String name;
  final String type;
  final String unit;
  final EnergyCfg cfg;
  final Map<DateTime, double> daily;
  final List<DbRow> rows;
  _Sel(this.id, this.name, this.type, this.unit, this.cfg, this.daily, this.rows);
}

/// Energy analysis: charts, costs and billing built from the meter readings.
class EnergyTab extends StatefulWidget {
  const EnergyTab({super.key});

  @override
  State<EnergyTab> createState() => _EnergyTabState();
}

class _EnergyTabState extends State<EnergyTab> {
  List<DbRow> _meters = [];
  Map<int, List<DbRow>> _readings = {};
  Map<int, EnergyCfg> _cfg = {};
  final Set<int> _selected = {};
  EnergyPeriod _period = EnergyPeriod.month;
  bool _showCost = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meters = await Db.meters();
    final all = await Db.readings();
    final by = <int, List<DbRow>>{};
    for (final r in all) {
      by.putIfAbsent((r['meter_id'] as num).toInt(), () => []).add(r);
    }
    if (!mounted) return;
    setState(() {
      _meters = meters;
      _readings = by;
      _cfg = _loadCfg();
      final ids = {for (final m in meters) (m['id'] as num).toInt()};
      _selected.removeWhere((i) => !ids.contains(i));
      if (_selected.isEmpty && meters.isNotEmpty) {
        _selected.add((meters.first['id'] as num).toInt());
      }
      _loading = false;
    });
  }

  int _idOf(DbRow m) => (m['id'] as num).toInt();

  void _tapMeter(DbRow m) {
    final id = _idOf(m);
    final type = m['type'] as String;
    setState(() {
      if (_selected.contains(id)) {
        if (_selected.length > 1) _selected.remove(id);
        return;
      }
      final sameType = _selected.every((s) {
        final o = _meters.firstWhere((x) => _idOf(x) == s);
        return o['type'] == type;
      });
      if (!sameType) _selected.clear();
      _selected.add(id);
    });
  }

  List<_Sel> _sel() {
    final out = <_Sel>[];
    for (final m in _meters) {
      final id = _idOf(m);
      if (!_selected.contains(id)) continue;
      final cfg = _cfg[id] ?? EnergyCfg();
      final rows = _readings[id] ?? const <DbRow>[];
      final pts = [
        for (final r in rows)
          EnergyReading.fromIso(
            r['date'] as String,
            (r['value'] as num).toDouble(),
            replaced: r['source'] == 'replaced',
          ),
      ];
      final type = m['type'] as String;
      final base = (m['unit'] as String?) ?? '';
      final unit = cfg.unit.isNotEmpty ? cfg.unit : (base.isNotEmpty ? base : defaultUnit(type));
      out.add(_Sel(id, m['name'] as String, type, unit, cfg,
          dailyUse(pts, factor: cfg.factor <= 0 ? 1 : cfg.factor), rows));
    }
    return out;
  }

  Map<DateTime, double> _combined(List<_Sel> s) {
    var d = <DateTime, double>{};
    for (final x in s) {
      d = addDaily(d, x.daily);
    }
    return d;
  }

  double _costRange(List<_Sel> s, DateTime a, DateTime b) {
    double c = 0;
    final days = b.difference(a).inDays;
    for (final x in s) {
      c += costOf(x.cfg, sumRange(x.daily, a, b), days);
    }
    return c;
  }

  bool _hasTariff(List<_Sel> s) => s.any((x) => x.cfg.rate > 0 || x.cfg.fixedMonthly > 0);

  String _fmt(double v) => plainNum(double.parse(v.toStringAsFixed(v.abs() >= 100 ? 0 : 1)));

  String _bucketLabel(Bucket b) {
    final d = b.start;
    switch (_period) {
      case EnergyPeriod.day:
        return '${d.day}/${d.month}';
      case EnergyPeriod.week:
        return '${d.day}/${d.month}';
      case EnergyPeriod.month:
        return tr(context, 'm${d.month}');
      case EnergyPeriod.quarter:
        return 'Q${(d.month - 1) ~/ 3 + 1}';
      case EnergyPeriod.year:
        return '${d.year}';
    }
  }

  String _periodName(EnergyPeriod p) {
    switch (p) {
      case EnergyPeriod.day:
        return tr(context, 'nrg_day');
      case EnergyPeriod.week:
        return tr(context, 'nrg_week');
      case EnergyPeriod.month:
        return tr(context, 'nrg_month');
      case EnergyPeriod.quarter:
        return tr(context, 'nrg_quarter');
      case EnergyPeriod.year:
        return tr(context, 'nrg_year');
    }
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_meters.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(tr(context, 'nrg_none'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Hw.muted, fontSize: 16)),
        ),
      );
    }
    final sel = _sel();
    final daily = _combined(sel);
    final today = dayOf(DateTime.now());
    final unit = sel.first.unit;
    final enough = daily.isNotEmpty;
    final cost = _hasTariff(sel);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
        children: [
          _meterChips(),
          _toolRow(sel),
          const SizedBox(height: 6),
          _periodChips(cost),
          if (!enough)
            _card(Text(tr(context, 'nrg_need_data'), style: const TextStyle(color: Hw.muted)))
          else ...[
            _summary(sel, daily, today, unit, cost),
            _barsCard(sel, daily, today, unit, cost),
            _compareCard(sel, daily, today, unit),
            _threeYears(daily, today, unit),
            _trendCards(daily, today, unit),
            _billingCard(sel, daily, today),
            _savingsCard(sel, daily, today, unit),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ pieces

  BoxDecoration _deco(Color c) => BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(c.withAlpha(40), Hw.surfaceHi), Hw.surface],
        ),
        border: Border.all(color: c.withAlpha(110)),
      );

  Widget _card(Widget child, {Color color = Hw.cyan, String? title, Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: _deco(color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            color: color, fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  if (trailing != null) trailing,
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }

  Widget _meterChips() {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final m in _meters)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                selected: _selected.contains(_idOf(m)),
                showCheckmark: false,
                avatar: Icon(
                  (m['type'] == 'electricity')
                      ? Icons.bolt
                      : (m['type'] == 'gas')
                          ? Icons.local_fire_department
                          : Icons.water_drop,
                  size: 18,
                  color: meterColor(m['type'] as String),
                ),
                label: Text(m['name'] as String),
                onSelected: (_) => _tapMeter(m),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolRow(List<_Sel> sel) {
    Widget btn(IconData i, String tip, VoidCallback f) => IconButton.filledTonal(
          tooltip: tip,
          style: IconButton.styleFrom(backgroundColor: const Color(0xFF14325A)),
          icon: Icon(i, color: Hw.cyan),
          onPressed: f,
        );
    return Row(
      children: [
        Expanded(
          child: Text(tr(context, 'nrg_group_hint'),
              style: const TextStyle(color: Hw.muted, fontSize: 12)),
        ),
        btn(Icons.tune, tr(context, 'nrg_tariff'), () => _tariffDialog(sel.first)),
        const SizedBox(width: 6),
        btn(Icons.swap_horiz, tr(context, 'nrg_replaced'), () => _replacedDialog(sel.first)),
        const SizedBox(width: 6),
        btn(Icons.file_upload_outlined, tr(context, 'nrg_import'), () => _importCsv(sel.first)),
        const SizedBox(width: 6),
        PopupMenuButton<String>(
          tooltip: tr(context, 'nrg_export'),
          icon: const Icon(Icons.ios_share, color: Hw.cyan),
          onSelected: (v) => v == 'csv' ? _exportCsv(sel) : _exportPdf(sel),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'csv', child: Text(tr(context, 'nrg_export_csv'))),
            PopupMenuItem(value: 'pdf', child: Text(tr(context, 'nrg_export_pdf'))),
          ],
        ),
      ],
    );
  }

  Widget _periodChips(bool cost) {
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 6,
            children: [
              for (final p in EnergyPeriod.values)
                ChoiceChip(
                  selected: _period == p,
                  showCheckmark: false,
                  label: Text(_periodName(p)),
                  onSelected: (_) => setState(() => _period = p),
                ),
            ],
          ),
        ),
        if (cost)
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: false, label: Text(tr(context, 'nrg_units'))),
              ButtonSegment(value: true, label: Text(tr(context, 'nrg_cost'))),
            ],
            selected: {_showCost},
            onSelectionChanged: (s) => setState(() => _showCost = s.first),
          ),
      ],
    );
  }

  Widget _stat(String label, String value, Color c) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: c.withAlpha(30),
          border: Border.all(color: c.withAlpha(120)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: c, fontSize: 11)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(List<_Sel> sel, Map<DateTime, double> daily, DateTime today, String unit,
      bool cost) {
    final b = buildBuckets(daily, _period, today);
    final cur = b.last;
    final prev = b[b.length - 2];
    final ch = changePct(cur.value, prev.value);
    final elapsed = math.max(1, today.difference(cur.start).inDays + 1);
    final avg = cur.value / elapsed;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Row(
            children: [
              _stat(tr(context, 'nrg_total_now'), '${_fmt(cur.value)} $unit', Hw.cyan),
              _stat(tr(context, 'nrg_avg_day'), '${_fmt(avg)} $unit', Hw.violet),
              _stat(
                  tr(context, 'nrg_vs_prev'),
                  ch == null ? '—' : '${ch >= 0 ? '▲' : '▼'} ${ch.abs().toStringAsFixed(0)}%',
                  ch == null || ch.abs() < 1
                      ? Hw.muted
                      : (ch > 0 ? Hw.red : Hw.green)),
            ],
          ),
          if (cost)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  _stat(tr(context, 'nrg_cost_now'),
                      money(_costRange(sel, cur.start, today.add(const Duration(days: 1)))),
                      Hw.amber),
                  _stat(tr(context, 'nrg_cost_prev'),
                      money(_costRange(sel, prev.start, prev.endExclusive)), Hw.gold),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _barsCard(List<_Sel> sel, Map<DateTime, double> daily, DateTime today, String unit,
      bool cost) {
    final b = buildBuckets(daily, _period, today);
    final useCost = _showCost && cost;
    final vals = [
      for (final x in b) useCost ? _costRange(sel, x.start, x.endExclusive) : x.value,
    ];
    return _card(
      SizedBox(
        height: 190,
        child: CustomPaint(
          size: Size.infinite,
          painter: _BarsPainter(
            values: vals,
            labels: [for (final x in b) _bucketLabel(x)],
            color: useCost ? Hw.amber : Hw.cyan,
            fmt: _fmt,
          ),
        ),
      ),
      title: '${tr(context, 'nrg_consumption')} · ${useCost ? app.currencySymbol : unit}',
    );
  }

  Widget _compareCard(
      List<_Sel> sel, Map<DateTime, double> daily, DateTime today, String unit) {
    final ms = DateTime.utc(today.year, today.month, 1);
    final me = DateTime.utc(today.year, today.month + 1, 1);
    final lastS = DateTime.utc(today.year, today.month - 1, 1);
    final ly = DateTime.utc(today.year - 1, today.month, 1);
    final lye = DateTime.utc(today.year - 1, today.month + 1, 1);
    final now = sumRange(daily, ms, me);
    final last = sumRange(daily, lastS, ms);
    final lastYear = sumRange(daily, ly, lye);
    Widget row(String l, double v, double? ch, Color c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(child: Text(l)),
              Text('${_fmt(v)} $unit', style: const TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(
                width: 70,
                child: Text(
                  ch == null ? '' : '${ch >= 0 ? '▲' : '▼'} ${ch.abs().toStringAsFixed(0)}%',
                  textAlign: TextAlign.end,
                  style: TextStyle(color: c, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
    Color cc(double? ch) => ch == null ? Hw.muted : (ch > 0 ? Hw.red : Hw.green);
    final c1 = changePct(now, last);
    final c2 = changePct(now, lastYear);
    return _card(
      Column(
        children: [
          row(tr(context, 'nrg_this_month'), now, null, Hw.muted),
          row(tr(context, 'nrg_last_month'), last, c1, cc(c1)),
          row(tr(context, 'nrg_same_last_year'), lastYear, c2, cc(c2)),
        ],
      ),
      color: Hw.violet,
      title: tr(context, 'nrg_compare'),
    );
  }

  Widget _threeYears(Map<DateTime, double> daily, DateTime today, String unit) {
    final y = today.year;
    final a = yearMonths(daily, y);
    final b = yearMonths(daily, y - 1);
    final c = yearMonths(daily, y - 2);
    final cols = [Hw.cyan, Hw.amber, Hw.violet];
    Widget key(Color col, String t) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(t, style: const TextStyle(fontSize: 12)),
          ]),
        );
    return _card(
      Column(
        children: [
          SizedBox(
            height: 160,
            child: CustomPaint(
              size: Size.infinite,
              painter: _LinesPainter(series: [c, b, a], colors: [cols[2], cols[1], cols[0]]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [key(cols[0], '$y'), key(cols[1], '${y - 1}'), key(cols[2], '${y - 2}')]),
        ],
      ),
      color: Hw.green,
      title: tr(context, 'nrg_three_years'),
    );
  }

  Widget _trendCards(Map<DateTime, double> daily, DateTime today, String unit) {
    final wd = weekdayAverage(daily, today);
    final mo = monthAverage(daily);
    // 2024-01-01 was a Monday, so day i + 1 gives Monday first.
    final wdLabels = [
      for (var i = 0; i < 7; i++) tr(context, 'nrg_wd${i + 1}'),
    ];
    final moLabels = [for (var i = 1; i <= 12; i++) tr(context, 'm$i')];
    return Column(
      children: [
        _card(
          SizedBox(
            height: 150,
            child: CustomPaint(
              size: Size.infinite,
              painter: _BarsPainter(values: wd, labels: wdLabels, color: Hw.green, fmt: _fmt),
            ),
          ),
          color: Hw.green,
          title: '${tr(context, 'nrg_weekday')} · $unit',
        ),
        _card(
          SizedBox(
            height: 150,
            child: CustomPaint(
              size: Size.infinite,
              painter: _BarsPainter(values: mo, labels: moLabels, color: Hw.gold, fmt: _fmt),
            ),
          ),
          color: Hw.gold,
          title: '${tr(context, 'nrg_by_month')} · $unit',
        ),
      ],
    );
  }

  Widget _billingCard(List<_Sel> sel, Map<DateTime, double> daily, DateTime today) {
    final first = sel.first;
    final bill = billingFor(first.cfg, first.daily, today);
    if (bill == null || (first.cfg.rate <= 0 && first.cfg.fixedMonthly <= 0)) {
      return _card(
        Row(
          children: [
            Expanded(
                child: Text(tr(context, 'nrg_set_tariff'),
                    style: const TextStyle(color: Hw.muted))),
            FilledButton.tonal(
                onPressed: () => _tariffDialog(first), child: Text(tr(context, 'nrg_tariff'))),
          ],
        ),
        color: Hw.amber,
        title: '${tr(context, 'nrg_billing')} · ${first.name}',
      );
    }
    Widget row(String l, String v, {Color? c, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(l)),
              Text(v,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.w900 : FontWeight.w700, color: c)),
            ],
          ),
        );
    final owe = bill.balanceSoFar >= 0;
    final projOwe = bill.projectedBalance >= 0;
    return _card(
      Column(
        children: [
          row(tr(context, 'nrg_bill_since'), prettyDate(context, isoDate(bill.start))),
          row(tr(context, 'nrg_used_so_far'), '${_fmt(bill.units)} ${first.unit}'),
          row(tr(context, 'nrg_cost_so_far'), money(bill.costSoFar)),
          row(tr(context, 'nrg_advance_paid'), money(bill.advancePaid)),
          const Divider(),
          row(owe ? tr(context, 'nrg_more_due') : tr(context, 'nrg_refund'),
              money(bill.balanceSoFar.abs()),
              c: owe ? Hw.red : Hw.green, bold: true),
          row(tr(context, 'nrg_proj_year'), money(bill.projectedYearCost)),
          row(projOwe ? tr(context, 'nrg_proj_more') : tr(context, 'nrg_proj_refund'),
              money(bill.projectedBalance.abs()),
              c: projOwe ? Hw.red : Hw.green),
          row(tr(context, 'nrg_new_advance'), money(bill.suggestedAdvance),
              c: Hw.gold, bold: true),
        ],
      ),
      color: Hw.amber,
      title: '${tr(context, 'nrg_billing')} · ${first.name}',
      trailing: IconButton(
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.edit, size: 18, color: Hw.amber),
        onPressed: () => _tariffDialog(first),
      ),
    );
  }

  Widget _savingsCard(
      List<_Sel> sel, Map<DateTime, double> daily, DateTime today, String unit) {
    final b = buildBuckets(daily, EnergyPeriod.month, today);
    final full = [for (final x in b.take(b.length - 1)) x.value].where((v) => v > 0).toList();
    if (full.length < 3) return const SizedBox.shrink();
    final avg = full.reduce((a, c) => a + c) / full.length;
    final sorted = [...full]..sort((a, c) => c.compareTo(a));
    final top = sorted.take(3).toList();
    double save = 0;
    for (final v in top) {
      save += math.max(0.0, v - avg);
    }
    final rate = sel.first.cfg.rate;
    final money_ = rate > 0 ? ' ≈ ${money(save * rate)}' : '';
    final text = tr(context, 'nrg_savings_text')
        .replaceAll('{u}', '${_fmt(save)} $unit')
        .replaceAll('{c}', money_.isEmpty ? '' : money_);
    return _card(
      Row(
        children: [
          const Icon(Icons.savings_outlined, color: Hw.green, size: 30),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
      color: Hw.green,
      title: tr(context, 'nrg_savings'),
    );
  }

  // ------------------------------------------------------------ dialogs

  Future<void> _tariffDialog(_Sel s) async {
    final c = s.cfg;
    final rate = TextEditingController(text: c.rate == 0 ? '' : fieldNum(c.rate));
    final fixed = TextEditingController(text: c.fixedMonthly == 0 ? '' : fieldNum(c.fixedMonthly));
    final adv = TextEditingController(text: c.advance == 0 ? '' : fieldNum(c.advance));
    final factor = TextEditingController(text: c.factor == 1 ? '' : fieldNum(c.factor));
    final unit = TextEditingController(text: c.unit);
    var start = c.billStart;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('${tr(context, 'nrg_tariff')} · ${s.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(rate, tr(context, 'nrg_rate')),
                _field(fixed, tr(context, 'nrg_fixed')),
                _field(adv, tr(context, 'nrg_advance')),
                _field(factor, tr(context, 'nrg_factor'), hint: tr(context, 'nrg_factor_hint')),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: unit,
                    decoration: InputDecoration(
                      labelText: tr(context, 'nrg_unit_label'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(start.isEmpty
                      ? tr(context, 'nrg_bill_start')
                      : '${tr(context, 'nrg_bill_start')}: ${prettyDate(context, start)}'),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.tryParse(start) ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setD(() => start = isoDate(d));
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(context, 'cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(context, 'save'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    double num_(TextEditingController t) =>
        double.tryParse(t.text.trim().replaceAll(',', '.')) ?? 0;
    final f = num_(factor);
    _cfg[s.id] = EnergyCfg(
      rate: num_(rate),
      fixedMonthly: num_(fixed),
      advance: num_(adv),
      factor: f <= 0 ? 1 : f,
      unit: unit.text.trim(),
      billStart: start,
    );
    await _saveCfg(_cfg);
    if (mounted) setState(() {});
  }

  Widget _field(TextEditingController c, String label, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: label,
            helperText: hint,
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  Future<void> _replacedDialog(_Sel s) async {
    final value = TextEditingController();
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('${tr(context, 'nrg_replaced')} · ${s.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr(context, 'nrg_replaced_hint'), style: const TextStyle(color: Hw.muted)),
              const SizedBox(height: 12),
              _field(value, tr(context, 'nrg_first_reading')),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(prettyDate(context, isoDate(date))),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setD(() => date = d);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(context, 'cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(context, 'save'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final v = double.tryParse(value.text.trim().replaceAll(',', '.'));
    if (v == null) return;
    await Db.saveReading({
      'meter_id': s.id,
      'value': v,
      'date': isoDate(date),
      'source': 'replaced',
      'note': tr(context, 'nrg_replaced'),
    });
    await _load();
  }

  // ------------------------------------------------------------ CSV and PDF

  DateTime? _parseDate(String t) {
    final s = t.trim();
    final iso = DateTime.tryParse(s);
    if (iso != null && RegExp(r'^\d{4}-\d{1,2}-\d{1,2}').hasMatch(s)) return dayOf(iso);
    final m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})').firstMatch(s);
    if (m != null) {
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final y = int.parse(m.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime.utc(y, mo, d);
    }
    return null;
  }

  Future<void> _importCsv(_Sel s) async {
    final bad = tr(context, 'nrg_import_bad');
    final done = tr(context, 'nrg_imported');
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (path == null || !mounted) return;
    int added = 0;
    try {
      final text = await File(path).readAsString();
      final have = {
        for (final r in s.rows) '${r['date']}|${(r['value'] as num).toDouble()}',
      };
      for (final line in const LineSplitter().convert(text)) {
        final delim = line.contains(';') ? ';' : (line.contains('\t') ? '\t' : ',');
        final parts = line.split(delim);
        if (parts.length < 2) continue;
        final d = _parseDate(parts[0].replaceAll('"', ''));
        if (d == null) continue;
        var vs = parts[1].replaceAll('"', '').trim();
        if (delim != ',') vs = vs.replaceAll(',', '.');
        final v = double.tryParse(vs);
        if (v == null) continue;
        final iso = isoDate(d);
        if (have.contains('$iso|$v')) continue;
        final note = parts.length > 2 ? parts.sublist(2).join(' ').replaceAll('"', '').trim() : '';
        await Db.saveReading({
          'meter_id': s.id,
          'value': v,
          'date': iso,
          'source': 'import',
          'note': note.isEmpty ? null : note,
        });
        have.add('$iso|$v');
        added++;
      }
    } catch (_) {}
    if (!mounted) return;
    toast(context, added == 0 ? bad : '$done: $added');
    await _load();
  }

  String _csvEsc(String s) => s.contains(',') || s.contains('"') || s.contains('\n')
      ? '"${s.replaceAll('"', '""')}"'
      : s;

  Future<void> _exportCsv(List<_Sel> sel) async {
    final failed = tr(context, 'backup_failed');
    try {
      final tmp = await getTemporaryDirectory();
      final stamp = isoDate(DateTime.now());
      final readings = StringBuffer('meter,date,reading,note\n');
      for (final x in sel) {
        for (final r in x.rows.reversed) {
          readings.writeln([
            _csvEsc(x.name),
            r['date'],
            (r['value'] as num).toDouble(),
            _csvEsc((r['note'] as String?) ?? ''),
          ].join(','));
        }
      }
      final f1 = File('${tmp.path}/housewise_energy_readings_$stamp.csv');
      await f1.writeAsString(readings.toString());

      final daily = _combined(sel);
      final today = dayOf(DateTime.now());
      final per = StringBuffer('period,start,end,units,cost\n');
      for (final p in [EnergyPeriod.month, EnergyPeriod.year]) {
        for (final b in buildBuckets(daily, p, today)) {
          per.writeln([
            p == EnergyPeriod.month ? 'month' : 'year',
            isoDate(b.start),
            isoDate(b.endExclusive.subtract(const Duration(days: 1))),
            b.value.toStringAsFixed(2),
            _costRange(sel, b.start, b.endExclusive).toStringAsFixed(2),
          ].join(','));
        }
      }
      final f2 = File('${tmp.path}/housewise_energy_summary_$stamp.csv');
      await f2.writeAsString(per.toString());
      if (!mounted) return;
      await deliverFiles(context, [f1.path, f2.path], 'Housewise energy');
    } catch (_) {
      if (mounted) toast(context, failed);
    }
  }

  String _ascii(String s) =>
      s.replaceAll('³', '3').replaceAll('²', '2').replaceAll(RegExp(r'[^\x20-\x7E]'), '?');

  Future<void> _exportPdf(List<_Sel> sel) async {
    final failed = tr(context, 'backup_failed');
    try {
      final daily = _combined(sel);
      final today = dayOf(DateTime.now());
      final unit = _ascii(sel.first.unit);
      final names = _ascii(sel.map((e) => e.name).join(', '));
      final months = buildBuckets(daily, EnergyPeriod.month, today);
      final years = buildBuckets(daily, EnergyPeriod.year, today);
      const navy = PdfColor.fromInt(0xFF0B1730);
      const gold = PdfColor.fromInt(0xFFB98A2E);
      pw.Widget cell(String t, {bool head = false, bool right = true}) => pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: pw.Text(t,
                textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
                style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: head ? pw.FontWeight.bold : pw.FontWeight.normal)),
          );
      pw.Widget table(List<Bucket> bs, String Function(Bucket) label) => pw.Table(
            border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            columnWidths: {0: const pw.FlexColumnWidth(2)},
            children: [
              pw.TableRow(children: [
                cell('Period', head: true, right: false),
                cell('Units ($unit)', head: true),
                cell('Cost', head: true),
              ]),
              for (final b in bs.reversed)
                pw.TableRow(children: [
                  cell(label(b), right: false),
                  cell(b.value.toStringAsFixed(1)),
                  cell(_costRange(sel, b.start, b.endExclusive).toStringAsFixed(0)),
                ]),
            ],
          );
      const mn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final doc = pw.Document(title: 'Housewise energy report', author: 'Housewise');
      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            color: navy,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('HOUSEWISE',
                    style: pw.TextStyle(
                        color: gold, fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.Text('Energy report',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 14)),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Meters: $names    Created: ${isoDate(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.Text('By month', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          table(months, (b) => '${mn[b.start.month - 1]} ${b.start.year}'),
          pw.SizedBox(height: 14),
          pw.Text('By year', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          table(years, (b) => '${b.start.year}'),
          pw.SizedBox(height: 14),
          pw.Text('Use between readings is spread evenly over the days. Costs use the tariff set in the app.',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        ],
      ));
      final tmp = await getTemporaryDirectory();
      final f = File('${tmp.path}/housewise_energy_${isoDate(DateTime.now())}.pdf');
      await f.writeAsBytes(await doc.save());
      if (!mounted) return;
      await deliverFiles(context, [f.path], 'Housewise energy');
    } catch (_) {
      if (mounted) toast(context, failed);
    }
  }
}

// ---------------------------------------------------------------- painters

class _BarsPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color color;
  final String Function(double) fmt;
  _BarsPainter(
      {required this.values, required this.labels, required this.color, required this.fmt});

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 22.0;
    const top = 16.0;
    final h = size.height - bottom - top;
    final maxV = values.fold<double>(0, (a, b) => math.max(a, b));
    final slot = size.width / values.length;
    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, top + h), Offset(size.width, top + h), grid);
    canvas.drawLine(Offset(0, top), Offset(size.width, top), grid);
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      final bh = maxV <= 0 ? 0.0 : v / maxV * h;
      final last = i == values.length - 1;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * slot + slot * 0.18, top + h - bh, slot * 0.64, math.max(bh, 1.0)),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withAlpha(last ? 255 : 120)],
          ).createShader(rect.outerRect),
      );
      _text(canvas, labels[i], Offset(i * slot, top + h + 4), slot, 9.5, Colors.white70);
      if (values.length <= 8 || i == values.length - 1 || v == maxV) {
        if (v > 0) {
          _text(canvas, fmt(v), Offset(i * slot - slot * 0.2, top + h - bh - 14), slot * 1.4,
              9.5, color);
        }
      }
    }
  }

  void _text(Canvas c, String t, Offset o, double w, double fs, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: fs, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: w);
    tp.paint(c, Offset(o.dx + (w - tp.width) / 2, o.dy));
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.values != values || old.color != color || old.labels != labels;
}

class _LinesPainter extends CustomPainter {
  final List<List<double>> series;
  final List<Color> colors;
  _LinesPainter({required this.series, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 18.0;
    final h = size.height - bottom;
    var maxV = 0.0;
    for (final s in series) {
      for (final v in s) {
        maxV = math.max(maxV, v);
      }
    }
    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = h - h * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final step = size.width / 11;
    for (var si = 0; si < series.length; si++) {
      final s = series[si];
      final path = Path();
      var started = false;
      for (var i = 0; i < 12; i++) {
        if (s[i] <= 0) continue;
        final p = Offset(i * step, maxV <= 0 ? h : h - s[i] / maxV * h);
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawCircle(p, 3, Paint()..color = colors[si]);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[si]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var i = 0; i < 12; i += 1) {
      final tp = TextPainter(
        text: TextSpan(text: '${i + 1}', style: const TextStyle(color: Colors.white60, fontSize: 9.5)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(i * step - tp.width / 2, h + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _LinesPainter old) => old.series != series;
}
