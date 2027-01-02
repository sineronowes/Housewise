import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'state.dart';

import 'l10n.dart';

final NumberFormat _money = NumberFormat('#,##0.##', 'en');
final NumberFormat _precise = NumberFormat('#,##0.######', 'en');

String money(double v) => '${app.currencySymbol} ${_money.format(v)}';

String plainNum(double v) => _money.format(v);

/// Meter readings keep three decimals (the red digits on water meters).
String readingNum(double v) => NumberFormat('#,##0.###', 'en').format(v);

/// Number with up to 6 decimals, used by the converter.
String preciseNum(double v) {
  if (v.isNaN || v.isInfinite) return '—';
  if (v != 0 && (v.abs() >= 1e12 || v.abs() < 1e-5)) {
    return v.toStringAsExponential(4);
  }
  return _precise.format(v);
}

/// Value for editing in a text field (no thousands separators).
String fieldNum(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

String _two(int n) => n.toString().padLeft(2, '0');

String isoDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String monthKey(DateTime d) => '${d.year}-${_two(d.month)}';

String prettyDate(BuildContext c, String iso) {
  final d = DateTime.parse(iso);
  return '${d.day} ${tr(c, 'm${d.month}')} ${d.year}';
}

String monthLabel(BuildContext c, String key) {
  final y = int.parse(key.substring(0, 4));
  final m = int.parse(key.substring(5, 7));
  return '${tr(c, 'm$m')} $y';
}

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirm(BuildContext c, String title, String body) async {
  final ok = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr(ctx, 'cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr(ctx, 'confirm')),
        ),
      ],
    ),
  );
  return ok == true;
}

Color incomeColor(BuildContext c) => const Color(0xFF3DDC97);
Color expenseColor(BuildContext c) => const Color(0xFFFF8A5B);
