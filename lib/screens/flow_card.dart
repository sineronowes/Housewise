import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../cashflow.dart';
import '../flow_pdf.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';

/// Interactive cash-flow chart: week / month / 6 months / year, touch for details, PDF export.
class FlowChartCard extends StatefulWidget {
  /// Changing this number makes the card reload its data.
  final int reloadTick;
  const FlowChartCard({super.key, this.reloadTick = 0});

  @override
  State<FlowChartCard> createState() => _FlowChartCardState();
}

class _FlowChartCardState extends State<FlowChartCard>
    with SingleTickerProviderStateMixin {
  FlowRange _range = FlowRange.sixMonths;
  List<FlowPoint> _points = const [];
  bool _showIncome = true;
  bool _showExpense = true;
  bool _showNet = false;
  int? _touch;
  bool _busy = false;
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _load();
  }

  @override
  void didUpdateWidget(FlowChartCard old) {
    super.didUpdateWidget(old);
    if (old.reloadTick != widget.reloadTick) _load();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final pts = await loadFlow(_range);
    if (!mounted) return;
    setState(() {
      _points = pts;
      _touch = null;
    });
    _anim.forward(from: 0);
  }

  void _setRange(FlowRange r) {
    if (r == _range) return;
    setState(() => _range = r);
    _load();
  }

  String _monthShort(int m) {
    final full = tr(context, 'm$m');
    return app.lang == 'en' && full.length > 3 ? full.substring(0, 3) : full;
  }

  List<String> _labels() {
    final monthly = flowMonthly(_range);
    return [
      for (var i = 0; i < _points.length; i++)
        if (monthly)
          _monthShort(_points[i].start.month)
        else if (_range == FlowRange.month && i % 5 != 0 && i != _points.length - 1)
          ''
        else
          '${_points[i].start.day}/${_points[i].start.month}',
    ];
  }

  List<String> _titles() {
    final monthly = flowMonthly(_range);
    return [
      for (final p in _points)
        monthly
            ? monthLabel(context, monthKey(p.start))
            : prettyDate(context, isoDate(p.start)),
    ];
  }

  FlowChartPainter _painter() => FlowChartPainter(
        points: _points,
        labels: _labels(),
        titles: _titles(),
        fmt: money,
        incomeName: tr(context, 'income'),
        expenseName: tr(context, 'expense'),
        netName: tr(context, 'net'),
        showIncome: _showIncome,
        showExpense: _showExpense,
        showNet: _showNet,
        progress: Curves.easeOutCubic.transform(_anim.value),
        touch: _touch,
      );

  void _touchAt(double dx, double width) {
    if (_points.isEmpty) return;
    final left = FlowChartPainter.leftPad;
    final w = width - left - FlowChartPainter.rightPad;
    final n = _points.length;
    final idx = n == 1 ? 0 : ((dx - left) / w * (n - 1)).round().clamp(0, n - 1).toInt();
    if (idx != _touch) setState(() => _touch = idx);
  }

  Future<void> _pdf() async {
    final failed = tr(context, 'backup_failed');
    setState(() => _busy = true);
    try {
      final path = await exportFlowPdf(
          range: _range, points: _points, currencyCode: app.currency);
      await SharePlus.instance.share(
          ShareParams(files: [XFile(path)], subject: 'Housewise cash flow'));
    } catch (_) {
      if (mounted) toast(context, failed);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sum = summarize(_points);
    return GlassCard(
      glow: Hw.cyan,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart, color: Hw.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr(context, 'cash_flow_title'),
                    style: const TextStyle(
                        color: Hw.text, fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: tr(context, 'export_pdf'),
                onPressed: _busy || _points.isEmpty ? null : _pdf,
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.picture_as_pdf, color: Hw.gold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _rangePills(context),
          const SizedBox(height: 12),
          _summaryRow(context, sum),
          const SizedBox(height: 10),
          _legend(context),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth;
              return Directionality(
                textDirection: TextDirection.ltr,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _touchAt(d.localPosition.dx, width),
                  onHorizontalDragStart: (d) => _touchAt(d.localPosition.dx, width),
                  onHorizontalDragUpdate: (d) => _touchAt(d.localPosition.dx, width),
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (context, _) => CustomPaint(
                      size: Size(width, 250),
                      painter: _painter(),
                    ),
                  ),
                ),
              );
            },
          ),
          Text(tr(context, 'touch_hint'),
              style: const TextStyle(color: Hw.muted, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _rangePills(BuildContext context) {
    final items = <(FlowRange, String)>[
      (FlowRange.week, tr(context, 'range_week')),
      (FlowRange.month, tr(context, 'range_month')),
      (FlowRange.sixMonths, tr(context, 'range_6m')),
      (FlowRange.year, tr(context, 'range_year')),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF070D1A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hw.gold.withAlpha(60)),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          for (final it in items)
            Expanded(
              child: GestureDetector(
                onTap: () => _setRange(it.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: it.$1 == _range
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: const LinearGradient(
                            colors: [Color(0xFFF0CF8F), Color(0xFFB8893A)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          boxShadow: [
                            BoxShadow(
                                color: Hw.gold.withAlpha(90),
                                blurRadius: 10,
                                offset: const Offset(0, 3)),
                          ],
                        )
                      : const BoxDecoration(),
                  child: Text(
                    it.$2,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: it.$1 == _range ? const Color(0xFF1B1405) : Hw.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryRow(BuildContext context, FlowSummary s) {
    Widget chip(String label, String value, Color c) => Expanded(
          child: Container(
            margin: const EdgeInsetsDirectional.only(end: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: c.withAlpha(22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.withAlpha(90)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Hw.muted, fontSize: 10.5)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: TextStyle(
                          color: c, fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        chip(tr(context, 'income'), compactMoney(s.income), flowIncomeColor),
        chip(tr(context, 'expense'), compactMoney(s.expense), flowExpenseColor),
        chip(tr(context, 'net'), compactMoney(s.net),
            s.net >= 0 ? flowNetColor : Hw.red),
      ],
    );
  }

  Widget _legend(BuildContext context) {
    Widget toggle(String label, Color c, bool on, VoidCallback tap) =>
        GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsetsDirectional.only(end: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: on ? c.withAlpha(36) : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? c : Hw.muted.withAlpha(80)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: on ? c : Hw.muted.withAlpha(120), shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontSize: 12, color: on ? Hw.text : Hw.muted)),
              ],
            ),
          ),
        );
    return Wrap(
      children: [
        toggle(tr(context, 'income'), flowIncomeColor, _showIncome,
            () => setState(() => _showIncome = !_showIncome)),
        toggle(tr(context, 'expense'), flowExpenseColor, _showExpense,
            () => setState(() => _showExpense = !_showExpense)),
        toggle(tr(context, 'net'), flowNetColor, _showNet,
            () => setState(() => _showNet = !_showNet)),
      ],
    );
  }
}

/// Short money text for small chips, e.g. "Rs 12.5k".
String compactMoney(double v) => '${app.currencySymbol} ${compactNum(v)}';

