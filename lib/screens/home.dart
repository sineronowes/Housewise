import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../meter_data.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import 'calculators.dart';
import 'converters.dart';
import 'expenses.dart';
import 'meters.dart';
import 'notes.dart';
import 'passwords.dart';
import 'receipts.dart';
import 'settings.dart';
import 'utilities.dart';
import 'vault_hub.dart';
import 'warranties.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  double _income = 0;
  double _expense = 0;
  double _unpaid = 0;
  double _paid = 0;
  int _billsDue = 0;
  int _warrantySoon = 0;
  List<MeterSummary> _meters = [];
  List<String> _monthLabels = [];
  List<double> _incomeSeries = [];
  List<double> _expenseSeries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final incomes = <double>[];
    final expenses = <double>[];
    final labels = <String>[];
    for (var i = 5; i >= 0; i--) {
      final d = DateTime(now.year, now.month - i, 1);
      final rows = await Db.txOfMonth(monthKey(d));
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
      incomes.add(inc);
      expenses.add(exp);
      labels.add('${d.month}');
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
      _income = incomes.last;
      _expense = expenses.last;
      _incomeSeries = incomes;
      _expenseSeries = expenses;
      _monthLabels = labels;
      _unpaid = unpaid;
      _paid = paid;
      _billsDue = due;
      _warrantySoon = soon;
      _meters = meters;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final readingsDue = _meters.where((m) => m.due).length;
    final balance = _income - _expense;
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        onDestinationSelected: (i) {
          if (i == 1) _open(const ExpensesScreen());
          if (i == 2) _open(const VaultHubScreen());
          if (i == 3) _open(const SettingsScreen());
        },
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: tr(context, 'nav_home')),
          NavigationDestination(
              icon: const Icon(Icons.swap_vert),
              label: tr(context, 'nav_money')),
          NavigationDestination(
              icon: const Icon(Icons.shield_outlined),
              selectedIcon: const Icon(Icons.shield),
              label: tr(context, 'nav_vault')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: tr(context, 'nav_settings')),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _header(context),
            const SizedBox(height: 16),
            _dashboard(context),
            const SizedBox(height: 12),
            if (_billsDue > 0)
              _banner(
                icon: Icons.notifications_active,
                text: '${tr(context, 'bills_due')}: $_billsDue',
                color: Hw.red,
                onTap: () => _open(const UtilitiesScreen()),
              ),
            if (readingsDue > 0)
              _banner(
                icon: Icons.speed,
                text: '${tr(context, 'readings_due')}: $readingsDue',
                color: Hw.amber,
                onTap: () => _open(const UtilitiesScreen(initialTab: 1)),
              ),
            if (_warrantySoon > 0)
              _banner(
                icon: Icons.verified_user,
                text: '${tr(context, 'warranty_ending')}: $_warrantySoon',
                color: Hw.green,
                onTap: () => _open(const WarrantiesScreen()),
              ),
            sectionTitle2(context, tr(context, 'tools')),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [
                _Tile(
                  Icons.receipt_long,
                  tr(context, 't_utils'),
                  _unpaid > 0
                      ? '${tr(context, 'unpaid_label')}: ${money(_unpaid)}'
                      : tr(context, 'all_paid'),
                  Hw.cyan,
                  () => _open(const UtilitiesScreen()),
                ),
                _Tile(
                  Icons.account_balance_wallet,
                  tr(context, 't_money'),
                  '${tr(context, 'balance')}: ${money(balance)}',
                  Hw.gold,
                  () => _open(const ExpensesScreen()),
                ),
                _Tile(
                  Icons.document_scanner,
                  tr(context, 't_receipts'),
                  tr(context, 'receipts_sub'),
                  Hw.amber,
                  () => _open(const ReceiptsScreen()),
                ),
                _Tile(
                  Icons.verified_user,
                  tr(context, 't_warranty'),
                  tr(context, 'warranty_sub'),
                  Hw.green,
                  () => _open(const WarrantiesScreen()),
                ),
                _Tile(
                  Icons.lock,
                  tr(context, 't_passwords'),
                  tr(context, 'passwords_sub'),
                  Hw.gold,
                  () => _open(const PasswordsScreen()),
                ),
                _Tile(
                  Icons.menu_book,
                  tr(context, 't_notes'),
                  '',
                  Hw.violet,
                  () => _open(const NotesScreen()),
                ),
                _Tile(
                  Icons.calculate,
                  tr(context, 't_calc'),
                  '',
                  Hw.cyan,
                  () => _open(const CalculatorsScreen()),
                ),
                _Tile(
                  Icons.swap_horiz,
                  tr(context, 't_conv'),
                  '',
                  Hw.amber,
                  () => _open(const ConvertersScreen()),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _meterCard(context),
            const SizedBox(height: 16),
            _cashFlow(context),
          ],
        ),
      ),
    );
  }

  Widget sectionTitle2(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(text,
            style: const TextStyle(
                color: Hw.gold, fontSize: 18, fontWeight: FontWeight.w700)),
      );

  Widget _header(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset('assets/logo.png', width: 52, height: 52),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(context, 'app_name').toUpperCase(),
                style: const TextStyle(
                  color: Hw.gold,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              Text(tr(context, 'tagline'),
                  style: const TextStyle(color: Hw.muted, fontSize: 13)),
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
    final spentPct =
        _income > 0 ? '${(_expense / _income * 100).toStringAsFixed(0)}% ${tr(context, 'spent_pct')}' : '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${tr(context, 'quick_dashboard')} · ${monthLabel(context, monthKey(DateTime.now()))}',
            style: const TextStyle(
                color: Hw.text, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ring(tr(context, 'income'), money(_income), '', Icons.attach_money,
                  Hw.cyan, incomeProgress),
              _ring(tr(context, 'expense'), money(_expense), spentPct,
                  Icons.arrow_downward, Hw.amber, expenseProgress),
              _ring(
                  tr(context, 'utility_balance'),
                  money(_unpaid),
                  _unpaid > 0 ? tr(context, 'unpaid_label') : tr(context, 'all_paid'),
                  Icons.power,
                  const Color(0xFF4FC3F7),
                  utilProgress),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ring(String label, String value, String sub, IconData icon,
      Color color, double progress) {
    return Expanded(
      child: Column(
        children: [
          SizedBox(
            width: 78,
            height: 78,
            child: CustomPaint(
              painter: _RingPainter(progress, color),
              child: Center(child: Icon(icon, color: color, size: 28)),
            ),
          ),
          const SizedBox(height: 8),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Hw.muted, fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: const TextStyle(
                    color: Hw.text, fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          if (sub.isNotEmpty)
            Text(sub,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Hw.muted, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _banner({
    required IconData icon,
    required String text,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withAlpha(110)),
            ),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(text,
                      style: const TextStyle(
                          color: Hw.text, fontWeight: FontWeight.w600)),
                ),
                Icon(Icons.chevron_right, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _meterCard(BuildContext context) {
    final shown = _meters.take(4).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassBox(glow: Hw.cyan),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights, color: Hw.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr(context, 'meter_usage'),
                  style: const TextStyle(
                      color: Hw.text, fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty) ...[
            Text(tr(context, 'no_meters_hint')),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => _open(const UtilitiesScreen(initialTab: 1)),
              child: Text(tr(context, 'add_meters')),
            ),
          ],
          for (final m in shown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: meterColor(m.type),
                    foregroundColor: Colors.white,
                    child: Icon(utilIcon(m.type), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(m.name, overflow: TextOverflow.ellipsis)),
                  TrendText(trend: m.trend, unit: m.unit),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cashFlow(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: glassBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(context, 'cash_flow'),
              style: const TextStyle(
                  color: Hw.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(
            children: [
              _legend(Hw.cyan, tr(context, 'income')),
              const SizedBox(width: 16),
              _legend(Hw.amber, tr(context, 'expense')),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 140,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: CustomPaint(
                size: const Size(double.infinity, 140),
                painter: _LinePainter(_incomeSeries, _expenseSeries, _monthLabels),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String label) => Row(
        children: [
          Container(
            width: 14,
            height: 4,
            decoration:
                BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Hw.muted, fontSize: 12)),
        ],
      );
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RingPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = color.withAlpha(45);
    canvas.drawCircle(center, radius, track);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = color;
    final p = progress.clamp(0.0, 1.0);
    if (p > 0) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2, 2 * math.pi * p, false, arc);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class _LinePainter extends CustomPainter {
  final List<double> income;
  final List<double> expense;
  final List<String> labels;
  _LinePainter(this.income, this.expense, this.labels);

  void _line(Canvas canvas, List<double> v, double maxV, Size size, Color c) {
    if (v.length < 2) return;
    final left = 0.0;
    final w = size.width - left;
    final h = size.height - 22;
    final path = Path();
    final pts = <Offset>[];
    for (var i = 0; i < v.length; i++) {
      final x = left + w * i / (v.length - 1);
      final y = h - (maxV > 0 ? v[i] / maxV * (h - 8) : 0) - 4;
      pts.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round
          ..color = c);
    for (final o in pts) {
      canvas.drawCircle(o, 3.5, Paint()..color = c);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Hw.muted.withAlpha(40)
      ..strokeWidth = 1;
    final h = size.height - 22;
    for (var i = 0; i < 4; i++) {
      final y = 4 + (h - 8) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    double maxV = 0;
    for (final v in [...income, ...expense]) {
      if (v > maxV) maxV = v;
    }
    _line(canvas, income, maxV, size, Hw.cyan);
    _line(canvas, expense, maxV, size, Hw.amber);
    for (var i = 0; i < labels.length; i++) {
      final tp = TextPainter(
        text: TextSpan(
            text: labels[i],
            style: const TextStyle(color: Hw.muted, fontSize: 11)),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = labels.length > 1
          ? size.width * i / (labels.length - 1)
          : size.width / 2;
      tp.paint(canvas, Offset(math.min(math.max(x - tp.width / 2, 0), size.width - tp.width), size.height - 16));
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final Color color;
  final VoidCallback onTap;
  const _Tile(this.icon, this.label, this.sub, this.color, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: glassBox(glow: color),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withAlpha(36),
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withAlpha(140)),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Hw.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Hw.muted, fontSize: 12),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
