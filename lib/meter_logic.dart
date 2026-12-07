/// Pure logic for meters: consumption trends.

class ReadingPoint {
  final DateTime date; // UTC midnight
  final double value;
  const ReadingPoint(this.date, this.value);

  factory ReadingPoint.fromIso(String iso, double value) {
    final p = iso.split('-');
    return ReadingPoint(
      DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
      value,
    );
  }
}

class Consumption {
  final double lastDelta; // units used in the latest interval
  final int lastDays; // days in the latest interval
  final double perWeek; // latest rate, scaled to 7 days
  final double? prevPerWeek; // previous interval rate, scaled to 7 days
  final double? changePct; // change of rate vs previous interval
  const Consumption(
      this.lastDelta, this.lastDays, this.perWeek, this.prevPerWeek, this.changePct);
}

/// Uses the daily rate between consecutive readings, so it works for weekly,
/// fortnightly and monthly readings alike. Negative steps (meter reset) are skipped.
Consumption? consumptionTrend(List<ReadingPoint> points) {
  final pts = [...points]..sort((a, b) => a.date.compareTo(b.date));
  final rates = <double>[];
  double lastDelta = 0;
  int lastDays = 0;
  for (var i = 1; i < pts.length; i++) {
    final days = pts[i].date.difference(pts[i - 1].date).inDays;
    final delta = pts[i].value - pts[i - 1].value;
    if (days <= 0 || delta < 0) continue;
    rates.add(delta / days);
    lastDelta = delta;
    lastDays = days;
  }
  if (rates.isEmpty) return null;
  final r1 = rates.last;
  final double? r0 = rates.length > 1 ? rates[rates.length - 2] : null;
  double? change;
  if (r0 != null && r0 > 0) change = (r1 - r0) / r0 * 100;
  return Consumption(lastDelta, lastDays, r1 * 7, r0 == null ? null : r0 * 7, change);
}
