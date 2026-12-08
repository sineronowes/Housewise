import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'cashflow.dart';

const List<String> _en = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _dayText(DateTime d) => '${d.day.toString().padLeft(2, '0')} ${_en[d.month - 1]} ${d.year}';
String _monthText(DateTime d) => '${_en[d.month - 1]} ${d.year}';

String _rangeName(FlowRange r) {
  switch (r) {
    case FlowRange.week:
      return 'Last 7 days';
    case FlowRange.month:
      return 'Last 30 days';
    case FlowRange.sixMonths:
      return 'Last 6 months';
    case FlowRange.year:
      return 'Last 12 months';
  }
}

String _num(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(v.abs() >= 1000 ? 0 : 2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  var out = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  if (out.endsWith('.00')) out = out.substring(0, out.length - 3);
  return neg ? '-$out' : out;
}

/// Builds a dark, print-ready A4 report of the chart and its numbers. Returns the file path.
Future<String> exportFlowPdf({
  required FlowRange range,
  required List<FlowPoint> points,
  required String currencyCode,
}) async {
  final monthly = flowMonthly(range);
  // Only periods that have entries are drawn and listed.
  final shown = points.where((p) => p.income != 0 || p.expense != 0).toList();
  final titles = <String>[
    for (final p in shown) monthly ? _monthText(p.start) : _dayText(p.start),
  ];
  final labels = <String>[
    for (final p in shown)
      monthly ? _en[p.start.month - 1] : '${p.start.day} ${_en[p.start.month - 1]}',
  ];
  String fmt(double v) => '$currencyCode ${_num(v)}';
  final sum = summarize(points);

  const bg = PdfColor.fromInt(0xFF070D1A);
  const panel = PdfColor.fromInt(0xFF0F1A2E);
  const gold = PdfColor.fromInt(0xFFD9B36B);
  const cyan = PdfColor.fromInt(0xFF35D0F0);
  const amber = PdfColor.fromInt(0xFFF0A24B);
  const green = PdfColor.fromInt(0xFF3DDC97);
  const text = PdfColor.fromInt(0xFFE8EDF7);
  const muted = PdfColor.fromInt(0xFF93A0B8);
  const line = PdfColor.fromInt(0xFF22304A);

  pw.Widget box(String label, String value, PdfColor c) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(right: 8),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: panel,
            border: pw.Border.all(color: c, width: 0.8),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label, style: const pw.TextStyle(color: muted, fontSize: 9)),
              pw.SizedBox(height: 3),
              pw.Text(value,
                  style: pw.TextStyle(color: c, fontSize: 13, fontWeight: pw.FontWeight.bold)),
            ],
          ),
        ),
      );

  pw.Widget cell(String t, {bool head = false, pw.TextAlign align = pw.TextAlign.right, PdfColor? c}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: pw.Text(
          t,
          textAlign: align,
          style: pw.TextStyle(
            color: c ?? (head ? gold : text),
            fontSize: 9,
            fontWeight: head ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  final now = DateTime.now();
  final doc = pw.Document(title: 'Housewise cash flow', author: 'Housewise');
  final first = points.first.start;
  final last = points.last.start;
  final period = monthly
      ? '${_monthText(first)} - ${_monthText(last)}'
      : '${_dayText(first)} - ${_dayText(last)}';

  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(30, 30, 30, 36),
        buildBackground: (ctx) =>
            pw.FullPage(ignoreMargins: true, child: pw.Container(color: bg)),
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Housewise  |  page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(color: muted, fontSize: 8)),
      ),
      build: (ctx) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text('HOUSEWISE',
                style: pw.TextStyle(color: gold, fontSize: 26, fontWeight: pw.FontWeight.bold)),
            pw.Text('Cash Flow Report',
                style: pw.TextStyle(color: text, fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(height: 1.4, color: gold),
        pw.SizedBox(height: 6),
        pw.Text('${_rangeName(range)}  |  $period  |  Currency: $currencyCode  |  Created ${_dayText(now)}',
            style: const pw.TextStyle(color: muted, fontSize: 9)),
        pw.SizedBox(height: 14),
        pw.Row(children: [
          box('Total income', fmt(sum.income), cyan),
          box('Total expenses', fmt(sum.expense), amber),
          box('Net', fmt(sum.net), sum.net >= 0 ? green : const PdfColor.fromInt(0xFFFF6B6B)),
          box('Saved', '${sum.savedPct.toStringAsFixed(0)}% of income', gold),
        ]),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: panel,
            border: pw.Border.all(color: line, width: 0.8),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
          ),
          child: shown.isEmpty
              ? pw.SizedBox(
                  height: 60,
                  child: pw.Center(
                      child: pw.Text('No entries in this period',
                          style: const pw.TextStyle(color: muted, fontSize: 10))))
              : pw.SizedBox(
                  height: 250,
                  child: pw.CustomPaint(
                    size: const PdfPoint(500, 250),
                    painter: (canvas, size) => _drawChart(
                      canvas, size, PdfFont.helvetica(doc.document), shown, labels),
                  ),
                ),
        ),
        pw.SizedBox(height: 14),
        pw.Text('Details',
            style: pw.TextStyle(color: gold, fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder(horizontalInside: pw.BorderSide(color: line, width: 0.5)),
          columnWidths: {
            0: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(2),
            3: pw.FlexColumnWidth(2),
          },
          children: [
            pw.TableRow(children: [
              cell('Period', head: true, align: pw.TextAlign.left),
              cell('Income', head: true),
              cell('Expenses', head: true),
              cell('Net', head: true),
            ]),
            for (var i = 0; i < shown.length; i++)
              pw.TableRow(children: [
                cell(titles[i], align: pw.TextAlign.left),
                cell(_num(shown[i].income), c: cyan),
                cell(_num(shown[i].expense), c: amber),
                cell(_num(shown[i].net), c: shown[i].net >= 0 ? green : const PdfColor.fromInt(0xFFFF6B6B)),
              ]),
          ],
        ),
      ],
    ),
  );
  final bytes = await doc.save();
  final tmp = await getTemporaryDirectory();
  final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  final name = 'housewise_cashflow_${range.name}_$stamp.pdf';
  final file = File(p.join(tmp.path, name));
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

void _trace(PdfGraphics c, List<double> xs, List<double> ys) {
  c.moveTo(xs[0], ys[0]);
  final n = xs.length;
  for (var i = 0; i < n - 1; i++) {
    final i0 = i > 0 ? i - 1 : i;
    final i3 = i + 2 < n ? i + 2 : i + 1;
    c.curveTo(
      xs[i] + (xs[i + 1] - xs[i0]) / 6,
      ys[i] + (ys[i + 1] - ys[i0]) / 6,
      xs[i + 1] - (xs[i3] - xs[i]) / 6,
      ys[i + 1] - (ys[i3] - ys[i]) / 6,
      xs[i + 1],
      ys[i + 1],
    );
  }
}

/// Modern vector chart: glowing dotted curves with ring markers, soft area fill
/// and a boxed grid. Only periods that have entries are plotted. Drawn straight
/// into the PDF, so it stays sharp at any zoom.
void _drawChart(PdfGraphics c, PdfPoint size, PdfFont font, List<FlowPoint> pts, List<String> labels) {
  const cyan = PdfColor.fromInt(0xFF35D0F0);
  const amber = PdfColor.fromInt(0xFFF0A24B);
  const green = PdfColor.fromInt(0xFF3DDC97);
  const muted = PdfColor.fromInt(0xFF93A0B8);
  const grid = PdfColor.fromInt(0xFF2A3A58);
  const dark = PdfColor.fromInt(0xFF0F1A2E);

  const left = 44.0, right = 12.0, bottom = 24.0, top = 22.0;
  final w = size.x - left - right;
  final h = size.y - bottom - top;
  var hi = 0.0, lo = 0.0;
  for (final p in pts) {
    hi = math.max(hi, math.max(p.income, math.max(p.expense, p.net)));
    lo = math.min(lo, math.min(p.net, math.min(p.income, p.expense)));
  }
  if (hi <= 0 && lo >= 0) hi = 1;
  final step = niceStep((hi - lo) / 4);
  final top0 = (hi / step).ceil() * step;
  final bot0 = (lo / step).floor() * step;
  final span = top0 - bot0 == 0 ? 1.0 : top0 - bot0;
  double yOf(double v) => bottom + (v - bot0) / span * h;

  final n = pts.length;
  final xs = <double>[
    for (var i = 0; i < n; i++) n == 1 ? left + w / 2 : left + w * 0.06 + w * 0.88 * i / (n - 1),
  ];

  // boxed grid
  c.setLineWidth(0.5);
  c.setStrokeColor(grid);
  for (var v = bot0; v <= top0 + step / 2; v += step) {
    final y = yOf(v);
    c.drawLine(left, y, left + w, y);
    c.strokePath();
    final t = compactNum(v);
    c.setFillColor(muted);
    c.drawString(font, 7, t, left - 5 - t.length * 3.6, y - 2.5);
  }
  for (final x in xs) {
    c.drawLine(x, bottom, x, bottom + h);
    c.strokePath();
  }
  c.drawRect(left, bottom, w, h);
  c.strokePath();

  final every = (n / 10).ceil();
  for (var i = 0; i < n; i++) {
    if (i % every != 0) continue;
    c.setFillColor(muted);
    c.drawString(font, 7.5, labels[i], xs[i] - labels[i].length * 1.9, 9);
  }

  final series = <(PdfColor, List<double>, bool)>[
    (cyan, [for (final p in pts) p.income], true),
    (amber, [for (final p in pts) p.expense], true),
    (green, [for (final p in pts) p.net], false),
  ];
  final base = yOf(math.max(0.0, bot0));
  for (final s in series) {
    final ys = [for (final v in s.$2) yOf(v)];
    if (n > 1) {
      if (s.$3) {
        c.saveContext();
        c.setGraphicState(PdfGraphicState(opacity: 0.13));
        c.setFillColor(s.$1);
        _trace(c, xs, ys);
        c.lineTo(xs.last, base);
        c.lineTo(xs.first, base);
        c.closePath();
        c.fillPath();
        c.restoreContext();
      }
      c.saveContext();
      c.setStrokeColor(s.$1);
      c.setLineCap(PdfLineCap.round);
      c.setLineWidth(8);
      c.setGraphicState(PdfGraphicState(opacity: 0.14));
      _trace(c, xs, ys);
      c.strokePath();
      c.setLineWidth(4);
      c.setGraphicState(PdfGraphicState(opacity: 0.22));
      _trace(c, xs, ys);
      c.strokePath();
      c.setGraphicState(PdfGraphicState(opacity: 1));
      c.setLineWidth(2.1);
      c.setLineDashPattern([0.1, 5]);
      _trace(c, xs, ys);
      c.strokePath();
      c.restoreContext();
    }
    for (var i = 0; i < n; i++) {
      c.saveContext();
      c.setGraphicState(PdfGraphicState(opacity: 0.25));
      c.setFillColor(s.$1);
      c.drawEllipse(xs[i], ys[i], 6, 6);
      c.fillPath();
      c.restoreContext();
      c.setFillColor(dark);
      c.drawEllipse(xs[i], ys[i], 3.6, 3.6);
      c.fillPath();
      c.setStrokeColor(s.$1);
      c.setLineWidth(1.7);
      c.drawEllipse(xs[i], ys[i], 3.6, 3.6);
      c.strokePath();
    }
  }

  // legend pills
  var lx = left;
  void pill(String t, PdfColor col) {
    c.setStrokeColor(col);
    c.setLineWidth(0.8);
    c.drawRRect(lx, size.y - 14, 54, 11, 5.5, 5.5);
    c.strokePath();
    c.setFillColor(col);
    c.drawEllipse(lx + 8, size.y - 8.5, 2.4, 2.4);
    c.fillPath();
    c.setFillColor(muted);
    c.drawString(font, 7, t, lx + 15, size.y - 11);
    lx += 62;
  }

  pill('Income', cyan);
  pill('Expense', amber);
  pill('Net', green);
}
