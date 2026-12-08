import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'db.dart';
import 'theme.dart';
import 'util.dart';

/// How far back the cash-flow chart looks.
enum FlowRange { week, month, sixMonths, year }

class FlowPoint {
  final DateTime start;
  double income;
  double expense;
  FlowPoint(this.start, {this.income = 0, this.expense = 0});
  double get net => income - expense;
}

class FlowSummary {
  final double income;
  final double expense;
  final double net;
  final double savedPct; // net as a share of income, 0 when there is no income
  final double avg; // average net per bucket
  const FlowSummary(this.income, this.expense, this.net, this.savedPct, this.avg);
}

bool flowMonthly(FlowRange r) => r == FlowRange.sixMonths || r == FlowRange.year;

int flowCount(FlowRange r) {
  switch (r) {
    case FlowRange.week:
      return 7;
    case FlowRange.month:
      return 30;
    case FlowRange.sixMonths:
      return 6;
    case FlowRange.year:
      return 12;
  }
}

DateTime flowStart(FlowRange r, DateTime now) {
  if (flowMonthly(r)) {
    return DateTime(now.year, now.month - (flowCount(r) - 1), 1);
  }
  return DateTime(now.year, now.month, now.day - (flowCount(r) - 1));
}

/// Groups transactions into days (week, month) or months (6 months, year).
List<FlowPoint> buildFlow(List<Map<String, Object?>> rows, FlowRange r, DateTime now) {
  final n = flowCount(r);
  final s = flowStart(r, now);
  final monthly = flowMonthly(r);
  final points = <FlowPoint>[
    for (var i = 0; i < n; i++)
      FlowPoint(monthly ? DateTime(s.year, s.month + i, 1) : DateTime(s.year, s.month, s.day + i)),
  ];
  final startUtc = DateTime.utc(s.year, s.month, s.day);
  for (final row in rows) {
    final d = DateTime.tryParse('${row['date']}');
    if (d == null) continue;
    final idx = monthly
        ? (d.year - s.year) * 12 + d.month - s.month
        : DateTime.utc(d.year, d.month, d.day).difference(startUtc).inDays;
    if (idx < 0 || idx >= n) continue;
    final a = (row['amount'] as num).toDouble();
    if (row['type'] == 'income') {
      points[idx].income += a;
    } else {
      points[idx].expense += a;
    }
  }
  return points;
}

Future<List<FlowPoint>> loadFlow(FlowRange r, {DateTime? now}) async {
  final n = now ?? DateTime.now();
  final rows = await Db.txSince(isoDate(flowStart(r, n)));
  return buildFlow(rows, r, n);
}

FlowSummary summarize(List<FlowPoint> pts) {
  double inc = 0;
  double exp = 0;
  for (final p in pts) {
    inc += p.income;
    exp += p.expense;
  }
  final net = inc - exp;
  return FlowSummary(inc, exp, net, inc > 0 ? net / inc * 100 : 0,
      pts.isEmpty ? 0 : net / pts.length);
}

/// 1, 2, 5 times a power of ten that is at least [raw].
double niceStep(double raw) {
  if (raw <= 0) return 1;
  final e = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / e;
  final nf = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
  return nf * e;
}

String compactNum(double v) {
  final a = v.abs();
  String t(double x, String suffix) {
    var s = x.toStringAsFixed(1);
    if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
    return '$s$suffix';
  }

  final sign = v < 0 ? '-' : '';
  if (a >= 1e9) return sign + t(a / 1e9, 'B');
  if (a >= 1e6) return sign + t(a / 1e6, 'M');
  if (a >= 1e3) return sign + t(a / 1e3, 'k');
  return sign + a.toStringAsFixed(0);
}

const Color flowIncomeColor = Hw.cyan;
const Color flowExpenseColor = Hw.amber;
const Color flowNetColor = Hw.green;

/// Smooth, glowing, touch-aware chart. Also used off-screen to render the PDF.
class FlowChartPainter extends CustomPainter {
  final List<FlowPoint> points;
  final List<String> labels; // x axis labels, one per point
  final List<String> titles; // tooltip heading, one per point
  final String Function(double) fmt;
  final String incomeName;
  final String expenseName;
  final String netName;
  final bool showIncome;
  final bool showExpense;
  final bool showNet;
  final double progress; // 0..1 reveal animation
  final int? touch;

  FlowChartPainter({
    required this.points,
    required this.labels,
    required this.titles,
    required this.fmt,
    required this.incomeName,
    required this.expenseName,
    required this.netName,
    this.showIncome = true,
    this.showExpense = true,
    this.showNet = false,
    this.progress = 1,
    this.touch,
  });

  static const double leftPad = 46;
  static const double rightPad = 12;
  static const double topPad = 12;
  static const double bottomPad = 26;

  TextPainter _tp(String text, Color c, double size,
      {FontWeight w = FontWeight.normal}) {
    return TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: c, fontSize: size, fontWeight: w)),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  Path _smooth(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 0; i < p.length - 1; i++) {
      final p0 = i > 0 ? p[i - 1] : p[i];
      final p1 = p[i];
      final p2 = p[i + 1];
      final p3 = i + 2 < p.length ? p[i + 2] : p[i + 1];
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }
    return path;
  }

  /// Dotted line: tiny round-capped dashes.
  void _dotted(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 0.1, m.length)), paint);
        d += 7;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    if (n == 0) return;
    final left = leftPad;
    final right = size.width - rightPad;
    final top = topPad;
    final bottom = size.height - bottomPad;
    final w = right - left;

    final series = <(Color, List<double>, int)>[
      if (showIncome) (flowIncomeColor, [for (final p in points) p.income], 0),
      if (showExpense) (flowExpenseColor, [for (final p in points) p.expense], 1),
      if (showNet) (flowNetColor, [for (final p in points) p.net], 2),
    ];
    var minV = 0.0;
    var maxV = 0.0;
    for (final s in series) {
      for (final v in s.$2) {
        if (v > maxV) maxV = v;
        if (v < minV) minV = v;
      }
    }
    if (maxV == minV) maxV = minV + 1;
    final step = niceStep((maxV - minV) / 4);
    final topVal = (maxV / step).ceil() * step;
    final botVal = (minV / step).floor() * step;
    final range = topVal - botVal;

    double xOf(int i) => n == 1 ? left + w / 2 : left + w * i / (n - 1);
    double yOf(double v) => bottom - (v - botVal) / range * (bottom - top);

    // grid and y labels
    final grid = Paint()
      ..color = Hw.muted.withAlpha(34)
      ..strokeWidth = 1;
    for (var v = botVal; v <= topVal + step / 2; v += step) {
      final y = yOf(v);
      canvas.drawLine(Offset(left, y), Offset(right, y), grid);
      final tp = _tp(compactNum(v), Hw.muted, 10.5);
      tp.paint(canvas, Offset(left - 6 - tp.width, y - tp.height / 2));
    }
    if (n <= 14) {
      for (var i = 0; i < n; i++) {
        canvas.drawLine(Offset(xOf(i), top), Offset(xOf(i), bottom), grid);
      }
    }
    canvas.drawRect(
        Rect.fromLTRB(left, top, right, bottom),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Hw.muted.withAlpha(50));
    if (botVal < 0) {
      canvas.drawLine(
        Offset(left, yOf(0)),
        Offset(right, yOf(0)),
        Paint()
          ..color = Hw.gold.withAlpha(120)
          ..strokeWidth = 1.3,
      );
    }

    // x labels, skipping any that would overlap
    var lastEnd = -1000.0;
    for (var i = 0; i < n && i < labels.length; i++) {
      if (labels[i].isEmpty) continue;
      final tp = _tp(labels[i], Hw.muted, 10.5);
      var x = xOf(i) - tp.width / 2;
      x = math.min(math.max(x, left - 8), size.width - tp.width);
      if (x < lastEnd + 6) continue;
      tp.paint(canvas, Offset(x, bottom + 8));
      lastEnd = x + tp.width;
    }

    // series, revealed left to right
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(
        left - 6, top - 8, left + (w + 12) * progress.clamp(0.0, 1.0), bottom + 6));
    final baseY = yOf(math.max(0.0, botVal));
    for (final s in series) {
      final color = s.$1;
      final pts = <Offset>[for (var i = 0; i < n; i++) Offset(xOf(i), yOf(s.$2[i]))];
      final line = n == 1 ? (Path()..moveTo(pts[0].dx - 1, pts[0].dy)..lineTo(pts[0].dx + 1, pts[0].dy)) : _smooth(pts);
      if (s.$3 != 2 && n > 1) {
        final area = Path.from(line)
          ..lineTo(pts.last.dx, baseY)
          ..lineTo(pts.first.dx, baseY)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withAlpha(95), color.withAlpha(0)],
            ).createShader(Rect.fromLTRB(left, top, right, bottom)),
        );
      }
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
          ..color = color.withAlpha(90),
      );
      _dotted(
          canvas,
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.6
            ..strokeCap = StrokeCap.round
            ..color = color);
      if (n <= 14) {
        for (final o in pts) {
          canvas.drawCircle(
              o,
              7,
              Paint()
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
                ..color = color.withAlpha(110));
          canvas.drawCircle(o, 4.6, Paint()..color = Hw.bg);
          canvas.drawCircle(
              o,
              4.6,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.2
                ..color = color);
        }
      }
    }
    canvas.restore();

    // touch scrubber and tooltip
    final t = touch;
    if (t != null && t >= 0 && t < n) {
      final x = xOf(t);
      canvas.drawLine(
        Offset(x, top),
        Offset(x, bottom),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Hw.gold.withAlpha(0), Hw.gold, Hw.gold.withAlpha(0)],
          ).createShader(Rect.fromLTRB(x - 1, top, x + 1, bottom))
          ..strokeWidth = 1.6,
      );
      for (final s in series) {
        final o = Offset(x, yOf(s.$2[t]));
        canvas.drawCircle(o, 9, Paint()..color = s.$1.withAlpha(70));
        canvas.drawCircle(o, 5.2, Paint()..color = Colors.white);
        canvas.drawCircle(o, 3.4, Paint()..color = s.$1);
      }
      _tooltip(canvas, size, x, top, t, series);
    }
  }

  void _tooltip(Canvas canvas, Size size, double x, double top, int t,
      List<(Color, List<double>, int)> series) {
    final title = _tp(t < titles.length ? titles[t] : '', Colors.white, 12.5,
        w: FontWeight.w700);
    final rows = <(Color, TextPainter, TextPainter)>[];
    for (final s in series) {
      final name = s.$3 == 0 ? incomeName : (s.$3 == 1 ? expenseName : netName);
      rows.add((s.$1, _tp(name, Hw.muted, 11.5), _tp(fmt(s.$2[t]), Colors.white, 11.5, w: FontWeight.w600)));
    }
    var nameW = 0.0;
    var valW = 0.0;
    for (final r in rows) {
      nameW = math.max(nameW, r.$2.width);
      valW = math.max(valW, r.$3.width);
    }
    final contentW = math.max(title.width, 14 + nameW + 12 + valW);
    final boxW = contentW + 24;
    final boxH = 14 + title.height + 6 + rows.length * 18.0 + 4;
    var bx = x + 14;
    if (bx + boxW > size.width - 4) bx = x - 14 - boxW;
    if (bx < 4) bx = 4;
    final by = top + 2;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, boxW, boxH), const Radius.circular(12));
    canvas.drawRRect(
      rect.shift(const Offset(0, 4)),
      Paint()
        ..color = Colors.black.withAlpha(170)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xF2203559), Color(0xF20A1325)],
        ).createShader(rect.outerRect),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Hw.gold.withAlpha(140),
    );
    title.paint(canvas, Offset(bx + 12, by + 8));
    var y = by + 8 + title.height + 6;
    for (final r in rows) {
      canvas.drawCircle(Offset(bx + 12 + 4, y + 9), 4, Paint()..color = r.$1);
      r.$2.paint(canvas, Offset(bx + 12 + 14, y + 9 - r.$2.height / 2));
      r.$3.paint(canvas, Offset(bx + boxW - 12 - r.$3.width, y + 9 - r.$3.height / 2));
      y += 18;
    }
  }

  @override
  bool shouldRepaint(FlowChartPainter old) => true;
}
