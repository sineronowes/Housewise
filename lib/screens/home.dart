import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../meter_data.dart';
import '../models.dart';
import '../util.dart';
import 'calculators.dart';
import 'converters.dart';
import 'expenses.dart';
import 'meters.dart';
import 'notes.dart';
import 'settings.dart';
import 'utilities.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  double _income = 0;
  double _expense = 0;
  int _billsDue = 0;
  List<MeterSummary> _meters = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
    final due = await Db.dueSoonCount();
    final meters = await loadMeterSummaries();
    if (!mounted) return;
    setState(() {
      _income = inc;
      _expense = exp;
      _billsDue = due;
      _meters = meters;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    _load();
  }

  Future<void> _scan() async {
    await chooseAndScan(context);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final balance = _income - _expense;
    final readingsDue = _meters.where((m) => m.due).length;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header(context, balance),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_billsDue > 0)
                  _banner(
                    icon: Icons.notifications_active,
                    text: '${tr(context, 'bills_due')}: $_billsDue',
                    bg: const Color(0xFFFFCDD2),
                    fg: const Color(0xFF7F1D1D),
                    onTap: () => _open(const UtilitiesScreen()),
                  ),
                if (readingsDue > 0)
                  _banner(
                    icon: Icons.speed,
                    text: '${tr(context, 'readings_due')}: $readingsDue',
                    bg: const Color(0xFFFFE0B2),
                    fg: const Color(0xFF7C2D12),
                    onTap: () => _open(const UtilitiesScreen(initialTab: 1)),
                  ),
                _meterCard(context),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 1.15,
                  children: [
                    _Tile(
                      Icons.account_balance_wallet,
                      tr(context, 't_money'),
                      const [Color(0xFF2E7D32), Color(0xFF66BB6A)],
                      () => _open(const ExpensesScreen()),
                    ),
                    _Tile(
                      Icons.receipt_long,
                      tr(context, 't_utils'),
                      const [Color(0xFFEF6C00), Color(0xFFFFB74D)],
                      () => _open(const UtilitiesScreen()),
                    ),
                    _Tile(
                      Icons.document_scanner,
                      tr(context, 't_scan'),
                      const [Color(0xFF1565C0), Color(0xFF42A5F5)],
                      _scan,
                    ),
                    _Tile(
                      Icons.menu_book,
                      tr(context, 't_notes'),
                      const [Color(0xFF6A1B9A), Color(0xFFBA68C8)],
                      () => _open(const NotesScreen()),
                    ),
                    _Tile(
                      Icons.calculate,
                      tr(context, 't_calc'),
                      const [Color(0xFF3949AB), Color(0xFF7986CB)],
                      () => _open(const CalculatorsScreen()),
                    ),
                    _Tile(
                      Icons.swap_horiz,
                      tr(context, 't_conv'),
                      const [Color(0xFF00838F), Color(0xFF4DD0E1)],
                      () => _open(const ConvertersScreen()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, double balance) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, top + 12, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF14B8A6), Color(0xFF22C55E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.home_rounded, color: Colors.white, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(context, 'app_name'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr(context, 'settings'),
                icon: const Icon(Icons.settings, color: Colors.white),
                onPressed: () => _open(const SettingsScreen()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${tr(context, 'this_month')} · ${monthLabel(context, monthKey(DateTime.now()))}',
            style: const TextStyle(color: Colors.white70, fontSize: 15),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _pill(tr(context, 'income'), money(_income), Icons.arrow_downward),
              const SizedBox(width: 10),
              _pill(tr(context, 'expense'), money(_expense), Icons.arrow_upward),
              const SizedBox(width: 10),
              _pill(tr(context, 'balance'), money(balance), Icons.account_balance_wallet),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(48),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: Colors.white70),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner({
    required IconData icon,
    required String text,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(icon, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(text,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
                ),
                Icon(Icons.chevron_right, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _meterCard(BuildContext context) {
    final shown = _meters.take(4).toList();
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.insights),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(context, 'meter_usage'),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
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
                    Expanded(
                      child: Text(m.name, overflow: TextOverflow.ellipsis),
                    ),
                    TrendText(trend: m.trend, unit: m.unit),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;
  const _Tile(this.icon, this.label, this.colors, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: colors.first.withAlpha(90),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(60),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.white, size: 30),
                ),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
