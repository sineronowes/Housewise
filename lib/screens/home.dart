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
  int _tick = 0;
  List<MeterSummary> _meters = [];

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
    for (final r in rows) {
      final a = (r['amount'] as num).toDouble();
      if (r['type'] == 'income') {
        inc += a;
      } else {
        exp += a;
      }
    }
    final bills = await Db.bills();
    double unpaid = 0;
    double paid = 0;
    for (final b in bills) {
      final a = (b['amount'] as num).toDouble();
      if ((b['paid'] as num).toInt() == 1) {
        paid += a;
      } else {
        unpaid += a;
      }
    }
    final due = await Db.dueSoonCount();
    final soon = await Db.warrantiesEndingSoon();
    final meters = await loadMeterSummaries();
    if (!mounted) return;
    setState(() {
      _income = inc;
      _expense = exp;
      _unpaid = unpaid;
      _paid = paid;
      _billsDue = due;
      _warrantySoon = soon;
      _meters = meters;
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
              _ring(tr(context, 'income'), money(_income), '', Icons.payments_rounded,
                  Hw.cyan, incomeProgress),
              _ring(tr(context, 'expense'), money(_expense), spentPct,
                  Icons.shopping_bag_rounded, Hw.amber, expenseProgress),
              _ring(
                  tr(context, 'utility_balance'),
                  money(_unpaid),
                  _unpaid > 0 ? tr(context, 'unpaid_label') : tr(context, 'all_paid'),
                  Icons.bolt_rounded,
                  const Color(0xFF4FC3F7),
                  utilProgress),
            ],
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

  Widget _ring(String label, String value, String sub, IconData icon,
      Color color, double progress) {
    return Expanded(
      child: Column(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => CustomPaint(
                painter: _Ring3DPainter(v, color),
                child: Center(child: Icon(icon, color: Hw.iconWhite, size: 22)),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Hw.purple, fontSize: 11, fontWeight: FontWeight.w600)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: hwTitle(size: 13, color: Hw.text)),
          ),
          if (sub.isNotEmpty)
            Text(sub,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Hw.muted, fontSize: 10)),
        ],
      ),
    );
  }
}

/// A ring that looks like a glowing tube: dark groove, gradient sweep, highlight.
class _Ring3DPainter extends CustomPainter {
  final double progress;
  final Color color;
  _Ring3DPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final stroke = 9.0;
    final r = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: c, radius: r);

    // inner dome (sphere feel)
    canvas.drawCircle(
      c,
      r - stroke / 2,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          colors: [color.withAlpha(90), color.withAlpha(12)],
        ).createShader(rect),
    );
    // groove
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0xFF050912),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withAlpha(30),
    );
    if (progress <= 0) return;
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    const start = -math.pi / 2;
    // glow
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 6
        ..strokeCap = StrokeCap.round
        ..color = color.withAlpha(70)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    // main arc with gradient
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
          startAngle: 0,
          endAngle: 2 * math.pi,
          colors: [color.withAlpha(150), Colors.white, color],
          transform: const GradientRotation(start),
        ).createShader(rect),
    );
    // highlight line on top of the tube
    canvas.drawArc(
      rect.deflate(stroke * 0.22),
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withAlpha(110),
    );
  }

  @override
  bool shouldRepaint(_Ring3DPainter old) =>
      old.progress != progress || old.color != color;
}
