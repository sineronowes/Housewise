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

/// Vector chart: income and expense bars for each period that has entries,
/// with the net as a line. Drawn straight into the PDF, so it stays sharp.
void _drawChart(PdfGraphics c, PdfPoint size, PdfFont font, List<FlowPoint> pts, List<String> labels) {
  const cyan = PdfColor.fromInt(0xFF35D0F0);
  const amber = PdfColor.fromInt(0xFFF0A24B);
  const green = PdfColor.fromInt(0xFF3DDC97);
  const muted = PdfColor.fromInt(0xFF93A0B8);
  const grid = PdfColor.fromInt(0xFF22304A);

  const left = 44.0, right = 8.0, bottom = 22.0, top = 8.0;
  final w = size.x - left - right;
  final h = size.y - bottom - top;
  var hi = 0.0, lo = 0.0;
  for (final p in pts) {
    hi = math.max(hi, math.max(p.income, math.max(p.expense, p.net)));
    lo = math.min(lo, p.net);
  }
  if (hi <= 0 && lo >= 0) hi = 1;
  final step = niceStep((hi - lo) / 4);
  final top0 = (hi / step).ceil() * step;
  final bot0 = (lo / step).floor() * step;
  final span = top0 - bot0 == 0 ? 1.0 : top0 - bot0;
  double yOf(double v) => bottom + (v - bot0) / span * h;

  // grid and y labels
  c.setLineWidth(0.4);
  for (var v = bot0; v <= top0 + step / 2; v += step) {
    final y = yOf(v);
    c.setStrokeColor(grid);
    c.drawLine(left, y, left + w, y);
    c.strokePath();
    final t = compactNum(v);
    c.setFillColor(muted);
    c.drawString(font, 7, t, left - 4 - t.length * 3.6, y - 2.5);
  }

  final n = pts.length;
  final slot = w / n;
  final barW = math.min(slot * 0.36, 16.0);
  final zero = yOf(0);
  final every = (n / 12).ceil();
  final xs = <double>[];
  for (var i = 0; i < n; i++) {
    final cx = left + slot * (i + 0.5);
    xs.add(cx);
    final p = pts[i];
    if (p.income > 0) {
      c.setFillColor(cyan);
      c.drawRect(cx - barW - 0.5, zero, barW, yOf(p.income) - zero);
      c.fillPath();
    }
    if (p.expense > 0) {
      c.setFillColor(amber);
      c.drawRect(cx + 0.5, zero, barW, yOf(p.expense) - zero);
      c.fillPath();
    }
    if (i % every == 0) {
      c.setFillColor(muted);
      c.drawString(font, 7, labels[i], cx - labels[i].length * 1.8, 8);
    }
  }

  // net line
  c.setStrokeColor(green);
  c.setLineWidth(1.4);
  for (var i = 0; i < n; i++) {
    final y = yOf(pts[i].net);
    if (i == 0) {
      c.moveTo(xs[i], y);
    } else {
      c.lineTo(xs[i], y);
    }
  }
  c.strokePath();
  c.setFillColor(green);
  for (var i = 0; i < n; i++) {
    c.drawEllipse(xs[i], yOf(pts[i].net), 2.2, 2.2);
    c.fillPath();
  }

  // legend
  c.setFillColor(cyan);
  c.drawRect(left + 4, size.y - 8, 6, 5);
  c.fillPath();
  c.setFillColor(muted);
  c.drawString(font, 7, 'Income', left + 13, size.y - 8);
  c.setFillColor(amber);
  c.drawRect(left + 52, size.y - 8, 6, 5);
  c.fillPath();
  c.setFillColor(muted);
  c.drawString(font, 7, 'Expense', left + 61, size.y - 8);
  c.setFillColor(green);
  c.drawRect(left + 104, size.y - 8, 6, 5);
  c.fillPath();
  c.setFillColor(muted);
  c.drawString(font, 7, 'Net', left + 113, size.y - 8);
}
