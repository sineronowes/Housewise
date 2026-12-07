import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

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

/// Draws the chart in high resolution and returns a PNG.
Future<Uint8List> renderChartPng(FlowChartPainter painter, ui.Size size, {double scale = 3}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.scale(scale, scale);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage((size.width * scale).round(), (size.height * scale).round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Builds a dark, print-ready A4 report of the chart and its numbers. Returns the file path.
Future<String> exportFlowPdf({
  required FlowRange range,
  required List<FlowPoint> points,
  required String currencyCode,
}) async {
  final monthly = flowMonthly(range);
  final labels = <String>[];
  final titles = <String>[];
  for (var i = 0; i < points.length; i++) {
    final d = points[i].start;
    titles.add(monthly ? _monthText(d) : _dayText(d));
    if (monthly) {
      labels.add(_en[d.month - 1]);
    } else {
      labels.add(range == FlowRange.month && i % 5 != 0 ? '' : '${d.day} ${_en[d.month - 1]}');
    }
  }
  String fmt(double v) => '$currencyCode ${_num(v)}';
  const size = ui.Size(720, 340);
  final png = await renderChartPng(
    FlowChartPainter(
      points: points,
      labels: labels,
      titles: titles,
      fmt: fmt,
      incomeName: 'Income',
      expenseName: 'Expense',
      netName: 'Net',
      showNet: true,
    ),
    size,
  );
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
  final first = points.first.start;
  final last = points.last.start;
  final period = monthly
      ? '${_monthText(first)} - ${_monthText(last)}'
      : '${_dayText(first)} - ${_dayText(last)}';

  final doc = pw.Document(title: 'Housewise cash flow', author: 'Housewise');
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
          child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain),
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
            for (var i = 0; i < points.length; i++)
              pw.TableRow(children: [
                cell(titles[i], align: pw.TextAlign.left),
                cell(_num(points[i].income), c: cyan),
                cell(_num(points[i].expense), c: amber),
                cell(_num(points[i].net), c: points[i].net >= 0 ? green : const PdfColor.fromInt(0xFFFF6B6B)),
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
