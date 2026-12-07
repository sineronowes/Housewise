import 'package:flutter/material.dart';

import 'util.dart';

Widget numField(
  TextEditingController c,
  String label,
  VoidCallback onChanged, {
  String? suffix,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => onChanged(),
    ),
  );
}

Widget sectionTitle(BuildContext c, String text) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(
      text,
      style: Theme.of(c)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
}

Widget resultRow(BuildContext c, String label, String value,
    {bool big = false, Color? color}) {
  final base = Theme.of(c).textTheme;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: big ? base.titleMedium : base.bodyLarge),
        ),
        Text(
          value,
          style: (big ? base.titleLarge : base.bodyLarge)
              ?.copyWith(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    ),
  );
}

Widget resultCard(BuildContext c, List<Widget> children) {
  return Card(
    margin: const EdgeInsets.only(top: 4, bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: children),
    ),
  );
}

/// Very small bar chart, no external packages.
class SimpleBars extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final double height;

  const SimpleBars({
    super.key,
    required this.labels,
    required this.values,
    this.height = 150,
  });

  String _compact(double v) =>
      v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(0);

  @override
  Widget build(BuildContext context) {
    double maxV = 0;
    for (final v in values) {
      if (v > maxV) maxV = v;
    }
    final color = Theme.of(context).colorScheme.primary;
    final double usable = height - 40;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_compact(values[i]),
                          style: const TextStyle(fontSize: 10)),
                      const SizedBox(height: 2),
                      Container(
                        height: maxV > 0 ? values[i] / maxV * usable : 0.0,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(labels[i], style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Wrap a child so it always lays out left-to-right (calculator keypad).
Widget ltr(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

Color statusColor(BuildContext c, String status) {
  switch (status) {
    case 'paid':
      return incomeColor(c);
    case 'overdue':
      return expenseColor(c);
    case 'due_soon':
      return Colors.orange.shade400;
    default:
      return Theme.of(c).colorScheme.onSurfaceVariant;
  }
}
