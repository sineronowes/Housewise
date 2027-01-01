import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../meter_data.dart';
import '../state.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import 'flow_card.dart';
import 'notes.dart';
import 'planner_card.dart';
import 'meters.dart';
import 'utilities.dart';
import 'warranties.dart';

/// Home tab: only the dashboard and the cash-flow graph.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  double _income = 0;
  double _expense = 0;
  double _unpaid = 0;
  double _paid = 0;
  int _billsDue = 0;
  int _warrantySoon = 0;
  int _noteCount = 0;
  int _tick = 0;
  List<MeterSummary> _meters = [];
  int? _expanded; // which ring is open: 0 income, 1 expense, 2 utility
  Map<String, double> _incCats = {};
  Map<String, double> _expCats = {};
  Map<String, double> _utilTot = {};
  Map<String, double> _utilUnpaid = {};

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Called by the shell whenever the Home tab is shown again.
  Future<void> reload() async {
    final rows = await Db.txOfMonth(monthKey(DateTime.now()));
    double inc = 0;
    double exp = 0;
    final incCats = <String, double>{};
    final expCats = <String, double>{};
    for (final r in rows) {
      final a = (r['amount'] as num).toDouble();
      final cat = (r['category'] as String?) ?? 'other';
      if (r['type'] == 'income') {
        inc += a;
        incCats[cat] = (incCats[cat] ?? 0) + a;
      } else {
        exp += a;
        expCats[cat] = (expCats[cat] ?? 0) + a;
      }
    }
    final bills = await Db.bills();
    double unpaid = 0;
    double paid = 0;
    final thisMonth = monthKey(DateTime.now());
    final utilTot = <String, double>{};
    final utilUnpaid = <String, double>{};
    for (final b in bills) {
      final a = (b['amount'] as num).toDouble();
      if (b['month'] == thisMonth) {
        final t = b['type'] as String;
        utilTot[t] = (utilTot[t] ?? 0) + a;
        if ((b['paid'] as num).toInt() != 1) utilUnpaid[t] = (utilUnpaid[t] ?? 0) + a;
      }
      if ((b['paid'] as num).toInt() == 1) {
        paid += a;
      } else {
        unpaid += a;
      }
    }
    final due = await Db.dueSoonCount();
    final soon = await Db.warrantiesEndingSoon();
    final meters = await loadMeterSummaries();
    final noteCount = (await Db.notes()).length;
    if (!mounted) return;
    setState(() {
      _income = inc;
      _expense = exp;
      _unpaid = unpaid;
      _paid = paid;
      _billsDue = due;
      _warrantySoon = soon;
      _noteCount = noteCount;
      _meters = meters;
      _incCats = incCats;
      _expCats = expCats;
      _utilTot = utilTot;
      _utilUnpaid = utilUnpaid;
      _tick++;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
          children: [
            _header(context),
            const SizedBox(height: 9),
            _dashboard(context),
            const SizedBox(height: 10),
            FlowChartCard(reloadTick: _tick),
            const SizedBox(height: 10),
            PlannerCard(reloadTick: _tick),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            boxShadow: [
              BoxShadow(
                  color: Hw.gold.withAlpha(70),
                  blurRadius: 12,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.asset('assets/logo.png', width: 44, height: 44),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GradientText(
                tr(context, 'app_name').toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Orbitron',
                  fontVariations: const [FontVariation('wght', 800)],
                  fontSize: 22,
                  letterSpacing: app.lang == 'en' ? 2.2 : 0,
                ),
              ),
              Text(
                tr(context, 'tagline'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                  color: Hw.cyan,
                  fontSize: 10.5,
                  letterSpacing: app.lang == 'en' ? 0.5 : 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dashboard(BuildContext context) {
    final maxV = math.max(_income, _expense);
    final incomeProgress = maxV > 0 ? _income / maxV : 0.0;
    final expenseProgress =
        _income > 0 ? math.min(1.0, _expense / _income) : (_expense > 0 ? 1.0 : 0.0);
    final billsTotal = _paid + _unpaid;
    final utilProgress = billsTotal > 0 ? _paid / billsTotal : 0.0;
    final spentPct = _income > 0
        ? '${(_expense / _income * 100).toStringAsFixed(0)}% ${tr(context, 'spent_pct')}'
        : '';
    final readingsDue = _meters.where((m) => m.due).length;
    final shown = _meters.take(3).toList();
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${tr(context, 'quick_dashboard')} · ${monthLabel(context, monthKey(DateTime.now()))}',
            style: hwTitle(size: 13.5, color: Hw.cyan),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ringTile(
                3,
                tr(context, 't_notes'),
                '$_noteCount',
                tr(context, 'quick_notes'),
                Icons.menu_book_rounded,
                _NotebookRingPainter(),
              ),
              _ringTile(
                0,
                tr(context, 'income'),
                money(_income),
                '',
                Icons.payments_rounded,
                _IncomeRingPainter(incomeProgress),
              ),
              _ringTile(
                1,
                tr(context, 'expense'),
                money(_expense),
                spentPct,
                Icons.shopping_bag_rounded,
                _ExpenseRingPainter(expenseProgress),
              ),
              _ringTile(
                2,
                tr(context, 'utility_balance'),
                money(_unpaid),
                _unpaid > 0 ? tr(context, 'unpaid_label') : tr(context, 'all_paid'),
                Icons.bolt_rounded,
                _SegmentRingPainter([
                  for (final t in _utilOrder)
                    if ((_utilTot[t] ?? 0) > 0) (_utilColor(t), _utilTot[t]!),
                ]),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded == null ? const SizedBox(width: double.infinity) : _detail(context),
          ),
          if (_expanded == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Center(
                child: Text(tr(context, 'tap_expand'),
                    style: const TextStyle(color: Hw.muted, fontSize: 10)),
              ),
            ),
          if (_billsDue > 0 || readingsDue > 0 || _warrantySoon > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_billsDue > 0)
                  _chip(Icons.notifications_active,
                      '${tr(context, 'bills_due')}: $_billsDue', Hw.red,
                      () => _open(const UtilitiesScreen())),
                if (readingsDue > 0)
                  _chip(Icons.speed, '${tr(context, 'readings_due')}: $readingsDue',
                      Hw.amber, () => _open(const UtilitiesScreen(initialTab: 1))),
                if (_warrantySoon > 0)
                  _chip(Icons.verified_user,
                      '${tr(context, 'warranty_ending')}: $_warrantySoon', Hw.green,
                      () => _open(const WarrantiesScreen())),
              ],
            ),
          ],
          if (shown.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Divider(height: 1),
            const SizedBox(height: 3),
            for (final m in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: meterColor(m.type),
                      foregroundColor: Colors.white,
                      child: Icon(utilIcon(m.type), size: 15, color: Hw.iconWhite),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                        child: Text(m.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: Hw.cyan))),
                    TrendText(trend: m.trend, unit: m.unit),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text, Color c, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: c.withAlpha(34),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.withAlpha(140)),
          boxShadow: [
            BoxShadow(color: c.withAlpha(50), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: c, size: 14),
            const SizedBox(width: 5),
            Text(text,
                style: const TextStyle(
                    color: Hw.text, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  static const _utilOrder = ['electricity', 'gas', 'water', 'internet', 'phone'];

  Color _utilColor(String t) {
    switch (t) {
      case 'electricity':
        return const Color(0xFFFFB84D);
      case 'gas':
        return const Color(0xFFEF5B4B);
      case 'water':
        return const Color(0xFF35B6F2);
      case 'internet':
        return const Color(0xFFB878FF);
      default:
        return const Color(0xFF45D6A0);
    }
  }

  Widget _ringTile(int i, String label, String value, String sub, IconData icon,
      CustomPainter painter) {
    final open = _expanded == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (i == 3) {
            _open(const NotesScreen());
            return;
          }
          setState(() => _expanded = open ? null : i);
        },
        child: Column(
          children: [
            SizedBox(
              width: 82,
              height: 82,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Transform.scale(
                      scale: open ? 1.06 : 0.9 + 0.1 * v,
                      child: CustomPaint(size: const Size(82, 82), painter: painter),
                    ),
                  ),
                  Icon(icon, color: Hw.iconWhite, size: 28),
                  Positioned(
                    right: 0,
                    bottom: 2,
                    child: Icon(i == 3 ? Icons.chevron_right : (open ? Icons.expand_less : Icons.touch_app),
                        size: 15, color: Hw.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Hw.purple, fontSize: 11.5, fontWeight: FontWeight.w700)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: hwTitle(size: 13.5, color: Colors.white)),
            ),
            if (sub.isNotEmpty)
              Text(sub,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Hw.muted, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  /// Breakdown shown under the rings when one is tapped.
  Widget _detail(BuildContext context) {
    final i = _expanded!;
    final rows = <(String, IconData, Color, double, String?)>[];
    String title;
    double total;
    VoidCallback? go;
    if (i == 2) {
      title = tr(context, 'utility_balance');
      total = _utilTot.values.fold(0.0, (a, b) => a + b);
      for (final t in _utilOrder) {
        final v = _utilTot[t];
        if (v == null || v <= 0) continue;
        final un = _utilUnpaid[t] ?? 0;
        rows.add((tr(context, t), utilIcon(t), _utilColor(t), v,
            un > 0 ? tr(context, 'unpaid_label') : tr(context, 'all_paid')));
      }
      go = () => _open(const UtilitiesScreen());
    } else {
      final map = i == 0 ? _incCats : _expCats;
      title = i == 0 ? tr(context, 'income') : tr(context, 'expense');
      total = map.values.fold(0.0, (a, b) => a + b);
      final keys = map.keys.toList()..sort((a, b) => map[b]!.compareTo(map[a]!));
      for (final k in keys.take(5)) {
        rows.add((tr(context, k), catIcon(k), i == 0 ? Hw.cyan : Hw.amber, map[k]!, null));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(60),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Hw.purple.withAlpha(70)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title · ${monthLabel(context, monthKey(DateTime.now()))}',
              style: hwTitle(size: 12.5, color: Hw.gold)),
          const SizedBox(height: 4),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(tr(context, 'no_entries_month'),
                  style: const TextStyle(color: Hw.muted, fontSize: 12)),
            ),
          for (final r in rows)
            InkWell(
              onTap: go,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(r.$2, size: 16, color: r.$3),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(r.$1,
                              style: const TextStyle(
                                  color: Hw.cyan, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ),
                        if (r.$5 != null)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: Text(r.$5!,
                                style: const TextStyle(color: Hw.purple, fontSize: 10.5)),
                          ),
                        Text(money(r.$4),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        value: total > 0 ? (r.$4 / total).clamp(0.0, 1.0) : 0,
                        backgroundColor: Colors.white.withAlpha(14),
                        valueColor: AlwaysStoppedAnimation(r.$3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                      child: Text(tr(context, 'total'),
                          style: const TextStyle(color: Hw.purple, fontSize: 11.5))),
                  Text(money(total),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Income: a bright, glassy light-cyan tube.
class _IncomeRingPainter extends CustomPainter {
  final double progress;
  _IncomeRingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const stroke = 13.0;
    final r = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: c, radius: r);
    const color = Hw.cyan;
    canvas.drawCircle(
        c,
        r - stroke / 2,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF16406B), Color(0xFF0A1830)],
          ).createShader(rect));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color.withAlpha(38));
    final sweep = 2 * math.pi * progress.clamp(0.0, 0.97);
    if (sweep <= 0) return;
    const start = -math.pi / 2 + 0.08;
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 8
          ..strokeCap = StrokeCap.round
          ..color = color.withAlpha(80)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: const [Color(0xFF7FE3F7), Colors.white, Color(0xFF35D0F0)],
            transform: GradientRotation(start),
          ).createShader(rect));
    canvas.drawArc(
        rect.deflate(stroke * 0.25),
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withAlpha(150));
  }

  @override
  bool shouldRepaint(_IncomeRingPainter old) => old.progress != progress;
}

/// Expense: a dark, deep tube with a warm amber core and a thin amber progress glow.
class _ExpenseRingPainter extends CustomPainter {
  final double progress;
  _ExpenseRingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const stroke = 13.0;
    final r = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
        c,
        r - stroke / 2,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.3, -0.4),
            colors: [Color(0xFF4A3524), Color(0xFF16100C)],
          ).createShader(rect));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = const Color(0xFF05070C));
    canvas.drawCircle(
        c,
        r + stroke / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withAlpha(34));
    canvas.drawCircle(
        c,
        r - stroke / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withAlpha(22));
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    const start = -math.pi / 2;
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = Hw.amber.withAlpha(110)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = Hw.amber);
  }

  @override
  bool shouldRepaint(_ExpenseRingPainter old) => old.progress != progress;
}

/// Utility: one coloured segment per bill type (electricity, gas, ...), sized by amount.
class _SegmentRingPainter extends CustomPainter {
  final List<(Color, double)> segs;
  _SegmentRingPainter(this.segs);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const stroke = 15.0;
    final r = size.width / 2 - stroke / 2 - 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
        c,
        r - stroke / 2,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF14284A), Color(0xFF080F1F)],
          ).createShader(rect));
    final list = segs.isEmpty
        ? const [
            (Color(0xFF3A4660), 1.0),
            (Color(0xFF3A4660), 1.0),
            (Color(0xFF3A4660), 1.0),
            (Color(0xFF3A4660), 1.0),
          ]
        : segs;
    final total = list.fold(0.0, (a, b) => a + b.$2);
    // every segment gets at least 12% of the circle so small bills stay visible
    final shares = [for (final s in list) math.max(s.$2 / total, 0.12)];
    final sum = shares.fold(0.0, (a, b) => a + b);
    const gap = 0.07;
    var a0 = -math.pi / 2;
    for (var i = 0; i < list.length; i++) {
      final sweep = 2 * math.pi * shares[i] / sum;
      final one = list.length == 1;
      final from = a0 + (one ? 0 : gap / 2);
      final len = one ? sweep : math.max(sweep - gap, 0.05);
      canvas.drawArc(
          rect,
          from,
          len,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke + 5
            ..color = list[i].$1.withAlpha(segs.isEmpty ? 0 : 70)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawArc(
          rect,
          from,
          len,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt
            ..color = list[i].$1);
      canvas.drawArc(
          rect.deflate(stroke * 0.28),
          from,
          len,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = Colors.white.withAlpha(90));
      a0 += sweep;
    }
  }

  @override
  bool shouldRepaint(_SegmentRingPainter old) => old.segs != segs;
}

class _NotebookRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 5;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..color = Hw.gold.withAlpha(40));
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..color = Hw.gold);
  }

  @override
  bool shouldRepaint(_NotebookRingPainter old) => false;
}
