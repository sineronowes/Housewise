import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db.dart';
import '../deliver.dart';
import '../l10n.dart';
import '../planner.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';

// ======================================================================= BMI

const _bmiBlue = Color(0xFF38A9F5);
const _bmiGreen = Color(0xFF34D399);
const _bmiAmber = Color(0xFFFBBF24);
const _bmiRed = Color(0xFFEF4444);

/// BMI class name key and colour for a value.
(String, Color) bmiClass(double b) {
  if (b < 18.5) return ('bmi_under', _bmiBlue);
  if (b < 25) return ('bmi_normal', _bmiGreen);
  if (b < 30) return ('bmi_over', _bmiAmber);
  return ('bmi_obese', _bmiRed);
}

double bmiOf(double kg, double cm) {
  final m = cm / 100;
  return kg / (m * m);
}

class BmiScreen extends StatefulWidget {
  const BmiScreen({super.key});

  @override
  State<BmiScreen> createState() => _BmiScreenState();
}

class _BmiScreenState extends State<BmiScreen> {
  bool _metric = true;
  final _name = TextEditingController();
  final _cm = TextEditingController();
  final _ft = TextEditingController();
  final _inch = TextEditingController();
  final _w = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _cm.dispose();
    _ft.dispose();
    _inch.dispose();
    _w.dispose();
    super.dispose();
  }

  double? get _heightCm {
    if (_metric) return double.tryParse(_cm.text.trim());
    final ft = double.tryParse(_ft.text.trim()) ?? 0;
    final inch = double.tryParse(_inch.text.trim()) ?? 0;
    final total = ft * 12 + inch;
    return total > 0 ? total * 2.54 : null;
  }

  double? get _weightKg {
    final v = double.tryParse(_w.text.trim());
    if (v == null) return null;
    return _metric ? v : v * 0.45359237;
  }

  double? get _bmi {
    final h = _heightCm;
    final w = _weightKg;
    if (h == null || w == null || h < 50 || h > 260 || w < 5 || w > 400) return null;
    return bmiOf(w, h);
  }

  Future<void> _pdf(double bmi) async {
    setState(() => _busy = true);
    try {
      final path = await exportBmiPdf(
        name: _name.text.trim(),
        heightCm: _heightCm!,
        weightKg: _weightKg!,
        bmi: bmi,
        labels: {
          for (final k in const [
            'bmi_under',
            'bmi_normal',
            'bmi_over',
            'bmi_obese',
          ])
            k: tr(context, k),
        },
      );
      if (!mounted) return;
      await deliverFiles(context, [path], 'Housewise BMI report');
    } catch (_) {
      if (mounted) toast(context, tr(context, 'backup_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {String? suffix, bool text = false}) {
    return TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      keyboardType: text
          ? TextInputType.name
          : const TextInputType.numberWithOptions(decimal: true),
      textCapitalization: text ? TextCapitalization.words : TextCapitalization.none,
      inputFormatters:
          text ? null : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      style: const TextStyle(color: Hw.text, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        isDense: true,
        filled: true,
        fillColor: const Color(0xFF0B1424),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Hw.cyan.withAlpha(140)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Hw.gold, width: 1.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bmi = _bmi;
    final cls = bmi == null ? null : bmiClass(bmi);
    final h = _heightCm;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 't_bmi'), style: hwTitle(size: 19))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity(horizontal: -2, vertical: -2),
            ),
            segments: [
              ButtonSegment(value: true, label: Text(tr(context, 'metric'))),
              ButtonSegment(value: false, label: Text(tr(context, 'imperial'))),
            ],
            selected: {_metric},
            onSelectionChanged: (s) => setState(() {
              _metric = s.first;
              _cm.clear();
              _ft.clear();
              _inch.clear();
              _w.clear();
            }),
          ),
          const SizedBox(height: 12),
          _field(_name, tr(context, 'bmi_name'), text: true),
          const SizedBox(height: 10),
          if (_metric)
            _field(_cm, tr(context, 'height'), suffix: 'cm')
          else
            Row(children: [
              Expanded(child: _field(_ft, tr(context, 'height'), suffix: 'ft')),
              const SizedBox(width: 10),
              Expanded(child: _field(_inch, tr(context, 'inches'), suffix: 'in')),
            ]),
          const SizedBox(height: 10),
          _field(_w, tr(context, 'weight'), suffix: _metric ? 'kg' : 'lb'),
          const SizedBox(height: 16),
          GlassCard(
            glow: cls?.$2 ?? Hw.cyan,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            child: Column(
              children: [
                SizedBox(
                  height: 170,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 12, end: bmi ?? 12),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => CustomPaint(
                      size: const Size(double.infinity, 170),
                      painter: _BmiGaugePainter(v, bmi != null),
                    ),
                  ),
                ),
                if (bmi == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(tr(context, 'bmi_enter'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Hw.muted, fontSize: 12.5)),
                  )
                else ...[
                  Text(bmi.toStringAsFixed(1),
                      style: hwTitle(size: 34, color: cls!.$2)),
                  Text(tr(context, cls.$1),
                      style: TextStyle(
                          color: cls.$2, fontSize: 16, fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          ),
          if (bmi != null && h != null) ...[
            const SizedBox(height: 12),
            _rangeCard(context, h, bmi),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : () => _pdf(bmi),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.picture_as_pdf),
              label: Text(tr(context, 'export_pdf')),
            ),
          ],
          const SizedBox(height: 12),
          Text(tr(context, 'bmi_note'),
              style: const TextStyle(color: Hw.muted, fontSize: 11, height: 1.35)),
        ],
      ),
    );
  }

  Widget _rangeCard(BuildContext context, double cm, double bmi) {
    final m = cm / 100;
    final lo = 18.5 * m * m;
    final hi = 24.9 * m * m;
    final kg = _weightKg!;
    String w(double kgv) => _metric
        ? '${kgv.toStringAsFixed(1)} kg'
        : '${(kgv / 0.45359237).toStringAsFixed(1)} lb';
    String? advice;
    if (kg > hi) {
      advice = '${tr(context, 'bmi_lose')} ${w(kg - hi)}';
    } else if (kg < lo) {
      advice = '${tr(context, 'bmi_gain')} ${w(lo - kg)}';
    } else {
      advice = tr(context, 'bmi_in_range');
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1424),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Hw.purple.withAlpha(70)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(context, 'bmi_healthy'),
              style: const TextStyle(
                  color: Hw.purple, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('${w(lo)}  –  ${w(hi)}',
              style: hwTitle(size: 18, color: Colors.white)),
          const SizedBox(height: 6),
          Text(advice, style: const TextStyle(color: Hw.cyan, fontSize: 13)),
        ],
      ),
    );
  }
}

class _BmiGaugePainter extends CustomPainter {
  final double bmi; // already clamped for animation
  final bool active;
  _BmiGaugePainter(this.bmi, this.active);

  static const double lo = 12, hi = 40;

  double _angle(double v) => math.pi + (v.clamp(lo, hi) - lo) / (hi - lo) * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height - 12);
    final r = math.min(size.width / 2 - 22, size.height - 30);
    final rect = Rect.fromCircle(center: c, radius: r);
    const stroke = 20.0;
    final zones = <(double, double, Color)>[
      (lo, 18.5, _bmiBlue),
      (18.5, 25, _bmiGreen),
      (25, 30, _bmiAmber),
      (30, hi, _bmiRed),
    ];
    for (final z in zones) {
      final a0 = _angle(z.$1);
      final a1 = _angle(z.$2);
      canvas.drawArc(
          rect,
          a0 + 0.012,
          a1 - a0 - 0.024,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke + 6
            ..color = z.$3.withAlpha(active ? 60 : 24)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
      canvas.drawArc(
          rect,
          a0 + 0.012,
          a1 - a0 - 0.024,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = z.$3.withAlpha(active ? 255 : 120));
    }
    // tick labels
    for (final v in const [18.5, 25.0, 30.0]) {
      final a = _angle(v);
      final o = c + Offset(math.cos(a), math.sin(a)) * (r + stroke / 2 + 10);
      final tp = TextPainter(
        text: TextSpan(
            text: v.toString().replaceAll('.0', ''),
            style: const TextStyle(color: Hw.muted, fontSize: 10.5)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
    // needle
    final a = _angle(bmi);
    final tip = c + Offset(math.cos(a), math.sin(a)) * (r - 8);
    canvas.drawLine(
        c,
        tip,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(c, 9, Paint()..color = Colors.white);
    canvas.drawCircle(c, 4, Paint()..color = Hw.bg);
  }

  @override
  bool shouldRepaint(_BmiGaugePainter old) => old.bmi != bmi || old.active != active;
}

/// Writes a one-page BMI report with a colour scale and returns the file path.
Future<String> exportBmiPdf({
  required String name,
  required double heightCm,
  required double weightKg,
  required double bmi,
  required Map<String, String> labels,
}) async {
  final doc = pw.Document(title: 'Housewise BMI report', author: 'Housewise');
  final now = DateTime.now();
  final cls = bmiClass(bmi);
  PdfColor pc(Color c) => PdfColor.fromInt(c.toARGB32());
  final m = heightCm / 100;
  final lo = 18.5 * m * m;
  final hi = 24.9 * m * m;
  const navy = PdfColor.fromInt(0xFF0B1424);
  const gold = PdfColor.fromInt(0xFFB8893A);
  const grey = PdfColor.fromInt(0xFF5B6678);
  final date = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

  pw.Widget row(String a, String b) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(children: [
          pw.SizedBox(width: 150, child: pw.Text(a, style: const pw.TextStyle(color: grey, fontSize: 12))),
          pw.Text(b, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: const pw.BoxDecoration(
                color: navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('HOUSEWISE',
                    style: pw.TextStyle(
                        color: const PdfColor.fromInt(0xFFD9B36B),
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text('BMI Report',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 16)),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          if (name.isNotEmpty) row('Name', name),
          row('Date', date),
          row('Height', '${heightCm.toStringAsFixed(1)} cm'),
          row('Weight', '${weightKg.toStringAsFixed(1)} kg'),
          pw.SizedBox(height: 18),
          pw.Text('Body Mass Index',
              style: pw.TextStyle(fontSize: 13, color: gold, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(bmi.toStringAsFixed(1),
                  style: pw.TextStyle(
                      fontSize: 44, color: pc(cls.$2), fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(width: 12),
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Text(labels[cls.$1] ?? '',
                    style: pw.TextStyle(
                        fontSize: 18, color: pc(cls.$2), fontWeight: pw.FontWeight.bold)),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.SizedBox(
            height: 70,
            child: pw.CustomPaint(
              size: const PdfPoint(520, 70),
              painter: (canvas, size) {
                const lo0 = 12.0, hi0 = 40.0;
                double xOf(double v) => (v.clamp(lo0, hi0) - lo0) / (hi0 - lo0) * size.x;
                final zones = <(double, double, Color)>[
                  (lo0, 18.5, _bmiBlue),
                  (18.5, 25, _bmiGreen),
                  (25, 30, _bmiAmber),
                  (30, hi0, _bmiRed),
                ];
                final font = PdfFont.helvetica(doc.document);
                for (final z in zones) {
                  canvas.setFillColor(pc(z.$3));
                  canvas.drawRRect(xOf(z.$1), 24, xOf(z.$2) - xOf(z.$1) - 1.5, 18, 4, 4);
                  canvas.fillPath();
                }
                canvas.setFillColor(grey);
                for (final v in const [18.5, 25.0, 30.0]) {
                  final t = v.toString().replaceAll('.0', '');
                  canvas.drawString(font, 8, t, xOf(v) - t.length * 2, 10);
                }
                final x = xOf(bmi);
                canvas.setFillColor(navy);
                canvas.moveTo(x, 44);
                canvas.lineTo(x - 6, 58);
                canvas.lineTo(x + 6, 58);
                canvas.closePath();
                canvas.fillPath();
                canvas.drawString(font, 8, bmi.toStringAsFixed(1), x - 8, 61);
              },
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Healthy weight for this height',
              style: pw.TextStyle(fontSize: 13, color: gold, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('${lo.toStringAsFixed(1)} kg  -  ${hi.toStringAsFixed(1)} kg',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 18),
          pw.Text('Categories',
              style: pw.TextStyle(fontSize: 13, color: gold, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          for (final z in [
            ('bmi_under', 'below 18.5', _bmiBlue),
            ('bmi_normal', '18.5 - 24.9', _bmiGreen),
            ('bmi_over', '25 - 29.9', _bmiAmber),
            ('bmi_obese', '30 and above', _bmiRed),
          ])
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Row(children: [
                pw.Container(width: 10, height: 10, color: pc(z.$3)),
                pw.SizedBox(width: 8),
                pw.SizedBox(width: 120, child: pw.Text(labels[z.$1] ?? '', style: const pw.TextStyle(fontSize: 11))),
                pw.Text(z.$2, style: const pw.TextStyle(fontSize: 11, color: grey)),
              ]),
            ),
          pw.Spacer(),
          pw.Text(
              'BMI is a general screening number. It does not measure body fat and is not a diagnosis. '
              'Talk to a doctor about your health.',
              style: const pw.TextStyle(fontSize: 9, color: grey)),
        ],
      ),
    ),
  );
  final tmp = await getTemporaryDirectory();
  final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  final file = File(p.join(tmp.path, 'housewise_bmi_$stamp.pdf'));
  await file.writeAsBytes(await doc.save(), flush: true);
  return file.path;
}

// ============================================================ period tracker

class PeriodScreen extends StatefulWidget {
  const PeriodScreen({super.key});

  @override
  State<PeriodScreen> createState() => _PeriodScreenState();
}

class _PeriodScreenState extends State<PeriodScreen> {
  List<DbRow> _rows = [];
  List<DateTime> _starts = [];
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _loaded = false;

  int get _periodLen => app.prefs.getInt('period_len') ?? 5;
  int get _cycleSetting => app.prefs.getInt('cycle_len') ?? 28;

  /// Average of the last few gaps between logged periods, or the setting.
  int get _cycle {
    if (_starts.length >= 2) {
      final gaps = <int>[];
      for (var i = 1; i < _starts.length; i++) {
        gaps.add(_starts[i].difference(_starts[i - 1]).inDays);
      }
      final recent = gaps.length > 6 ? gaps.sublist(gaps.length - 6) : gaps;
      final avg = recent.reduce((a, b) => a + b) / recent.length;
      return avg.round().clamp(20, 45);
    }
    return _cycleSetting;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.periods();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _starts = [for (final r in rows) dateOnly(DateTime.parse(r['start'] as String))];
      _loaded = true;
    });
  }

  Future<void> _log() async {
    final d = await showDatePicker(
      context: context,
      initialDate: dateOnly(DateTime.now()),
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null) return;
    await Db.addPeriod(isoDate(dateOnly(d)));
    _load();
  }

  Future<void> _settings() async {
    var cycle = _cycleSetting;
    var len = _periodLen;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          Widget stepper(String label, int value, int min, int max, void Function(int) on) =>
              Row(children: [
                Expanded(child: Text(label)),
                IconButton(
                    onPressed: value > min ? () => setD(() => on(value - 1)) : null,
                    icon: const Icon(Icons.remove_circle_outline)),
                Text('$value', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                IconButton(
                    onPressed: value < max ? () => setD(() => on(value + 1)) : null,
                    icon: const Icon(Icons.add_circle_outline)),
              ]);
          return AlertDialog(
            title: Text(tr(ctx, 'period_settings')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                stepper(tr(ctx, 'cycle_length'), cycle, 20, 45, (v) => cycle = v),
                stepper(tr(ctx, 'period_length'), len, 2, 10, (v) => len = v),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'save'))),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    await app.prefs.setInt('cycle_len', cycle);
    await app.prefs.setInt('period_len', len);
    if (mounted) setState(() {});
  }

  // ---- calendar maths
  bool _inRange(DateTime d, DateTime a, DateTime b) => !d.isBefore(a) && !d.isAfter(b);

  /// Cycle starts: logged ones plus three predicted after the last.
  List<(DateTime, bool)> get _allStarts {
    final out = <(DateTime, bool)>[for (final s in _starts) (s, true)];
    if (_starts.isNotEmpty) {
      for (var k = 1; k <= 4; k++) {
        out.add((_starts.last.add(Duration(days: _cycle * k)), false));
      }
    }
    return out;
  }

  DateTime _ovulationFor(int i, List<(DateTime, bool)> all) {
    final next = i + 1 < all.length ? all[i + 1].$1 : all[i].$1.add(Duration(days: _cycle));
    return next.subtract(const Duration(days: 14));
  }

  ({bool period, bool predicted, bool fertile, bool ovulation}) _mark(DateTime d) {
    final all = _allStarts;
    var period = false, predicted = false, fertile = false, ovulation = false;
    for (var i = 0; i < all.length; i++) {
      final s = all[i];
      if (_inRange(d, s.$1, s.$1.add(Duration(days: _periodLen - 1)))) {
        if (s.$2) {
          period = true;
        } else {
          predicted = true;
        }
      }
      if (i + 1 < all.length || i == all.length - 1) {
        final ov = _ovulationFor(i, all);
        if (d == ov) ovulation = true;
        if (_inRange(d, ov.subtract(const Duration(days: 5)), ov.add(const Duration(days: 1)))) {
          fertile = true;
        }
      }
    }
    return (period: period, predicted: predicted, fertile: fertile, ovulation: ovulation);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 't_period'), style: hwTitle(size: 19)),
        actions: [
          IconButton(
              tooltip: tr(context, 'period_settings'),
              onPressed: _settings,
              icon: const Icon(Icons.tune, color: Hw.iconWhite)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _rose,
        foregroundColor: Colors.white,
        onPressed: _log,
        icon: const Icon(Icons.water_drop),
        label: Text(tr(context, 'log_period')),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
              children: [
                _summary(context),
                const SizedBox(height: 12),
                _calendar(context),
                const SizedBox(height: 8),
                _legend(),
                if (_rows.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(tr(context, 'period_history'),
                      style: hwTitle(size: 15, color: const Color(0xFFE8C98A))),
                  const SizedBox(height: 6),
                  for (final r in _rows.reversed.take(12))
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: const Color(0xFF1C2540),
                        border: Border.all(color: Colors.white.withAlpha(24)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.water_drop, color: _rose, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(prettyDate(context, r['start'] as String),
                              style: const TextStyle(color: Hw.text, fontSize: 15)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18, color: Colors.white54),
                          onPressed: () async {
                            await Db.deletePeriod((r['id'] as num).toInt());
                            _load();
                          },
                        ),
                      ]),
                    ),
                ],
                const SizedBox(height: 12),
                Text(tr(context, 'period_note'),
                    style: const TextStyle(color: Hw.muted, fontSize: 11, height: 1.35)),
              ],
            ),
    );
  }

  static const Color _rose = Color(0xFFF0708E);
  static const Color _teal = Color(0xFF3FB9A2);

  Widget _summary(BuildContext context) {
    BoxDecoration card() => BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF3A2A5C), Color(0xFF241B3F), Color(0xFF1A2540)],
          ),
          border: Border.all(color: Colors.white.withAlpha(50)),
          boxShadow: [
            BoxShadow(color: _rose.withAlpha(60), blurRadius: 18, offset: const Offset(0, 8)),
          ],
        );
    if (_starts.isEmpty) {
      return Container(
        decoration: card(),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.water_drop, color: _rose, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Text(tr(context, 'period_empty'),
                style: const TextStyle(color: Hw.text, fontSize: 14, height: 1.4)),
          ),
        ]),
      );
    }
    final today = dateOnly(DateTime.now());
    final all = _allStarts;
    final last = _starts.last;
    final day = today.difference(last).inDays + 1;
    var nextIdx = _starts.length;
    while (nextIdx < all.length - 1 && all[nextIdx].$1.isBefore(today)) {
      nextIdx++;
    }
    final next = all[nextIdx].$1;
    final inDays = next.difference(today).inDays;
    final ov = _ovulationFor(nextIdx - 1, all);
    String d(DateTime x) => prettyDate(context, isoDate(x));

    Widget cell(String label, String value, Color c) => Expanded(
          child: Container(
            margin: const EdgeInsetsDirectional.only(end: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withAlpha(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                const SizedBox(height: 3),
                Text(value,
                    style: TextStyle(color: c, fontSize: 15, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        );

    return Container(
      decoration: card(),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('${tr(context, 'cycle_day')} ${day > 0 ? day : '-'}',
                style: const TextStyle(
                    fontFamily: 'Poppins',
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800)),
            const SizedBox(width: 6),
            const Icon(Icons.water_drop, color: _rose, size: 26),
            const Spacer(),
            Flexible(
              child: Text('${tr(context, 'cycle_length')}: $_cycle',
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            cell(
                tr(context, 'next_period'),
                inDays <= 0 ? tr(context, 'today') : '${tr(context, 'in_days')} $inDays',
                const Color(0xFFFF8FA8)),
            cell(tr(context, 'ovulation'), d(ov), const Color(0xFF6FE3C7)),
          ]),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                colors: [_teal.withAlpha(90), const Color(0xFF3B82F6).withAlpha(90)],
              ),
              border: Border.all(color: _teal.withAlpha(120)),
            ),
            child: Text(
                '${tr(context, 'fertile_window')}: ${d(ov.subtract(const Duration(days: 5)))} – ${d(ov.add(const Duration(days: 1)))}',
                style: const TextStyle(
                    color: Color(0xFF9FF3E0), fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _calendar(BuildContext context) {
    final first = _month;
    final days = daysInMonth(first.year, first.month);
    final offset = first.weekday - 1;
    final rows = ((offset + days) / 7).ceil();
    final today = dateOnly(DateTime.now());
    Widget cell(int n) {
      if (n < 1 || n > days) return const Expanded(child: SizedBox(height: 44));
      final d = DateTime(first.year, first.month, n);
      final m = _mark(d);
      Color? fill;
      Color? border;
      Color? glow;
      if (m.period) {
        fill = _rose.withAlpha(235);
        glow = _rose;
      } else if (m.fertile) {
        fill = _teal.withAlpha(150);
        glow = _teal;
      }
      if (m.predicted) border = _rose;
      if (m.ovulation) {
        border = const Color(0xFF7CF5C8);
        glow = _teal;
      }
      final isToday = d == today;
      if (isToday && border == null) border = Colors.white;
      return Expanded(
        child: Center(
          child: Container(
            width: 38,
            height: 38,
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: border == null ? null : Border.all(color: border, width: 2),
              boxShadow: glow == null
                  ? null
                  : [BoxShadow(color: glow.withAlpha(120), blurRadius: 10, spreadRadius: 0.5)],
            ),
            alignment: Alignment.center,
            child: Text('$n',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: isToday || m.period ? FontWeight.w800 : FontWeight.w500,
                    fontSize: 14)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A3654), Color(0xFF1C2540)],
        ),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Column(
        children: [
          Row(children: [
            IconButton(
                onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month - 1, 1)),
                icon: const Icon(Icons.chevron_left, color: Colors.white70)),
            Expanded(
              child: Text(monthLabel(context, monthKey(_month)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            IconButton(
                onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month + 1, 1)),
                icon: const Icon(Icons.chevron_right, color: Colors.white70)),
          ]),
          Row(children: [
            for (var i = 1; i <= 7; i++)
              Expanded(
                child: Text(tr(context, 'wd$i'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
              ),
          ]),
          const SizedBox(height: 4),
          for (var r = 0; r < rows; r++)
            Row(children: [for (var c = 0; c < 7; c++) cell(r * 7 + c - offset + 1)]),
        ],
      ),
    );
  }

  Widget _legend() {
    Widget dot(Color c, String t, {bool ring = false}) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ring ? null : c,
                border: ring ? Border.all(color: c, width: 1.6) : null,
              ),
            ),
            const SizedBox(width: 5),
            Text(t, style: const TextStyle(color: Hw.muted, fontSize: 11)),
          ]),
        );
    return Wrap(
      runSpacing: 4,
      children: [
        dot(_rose, tr(context, 'lg_period')),
        dot(_rose, tr(context, 'lg_predicted'), ring: true),
        dot(_teal, tr(context, 'lg_fertile')),
        dot(const Color(0xFF7CF5C8), tr(context, 'ovulation'), ring: true),
      ],
    );
  }
}
