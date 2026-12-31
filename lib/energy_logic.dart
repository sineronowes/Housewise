/// Pure logic for the Energy tab: daily use, buckets, comparisons, billing.

class EnergyReading {
  final DateTime date; // UTC midnight
  final double value;
  final bool replaced; // first reading of a new physical meter
  const EnergyReading(this.date, this.value, this.replaced);

  factory EnergyReading.fromIso(String iso, double value, {bool replaced = false}) {
    final p = iso.split('-');
    return EnergyReading(
      DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
      value,
      replaced,
    );
  }
}

/// Tariff and unit settings of one meter.
class EnergyCfg {
  double rate; // price per displayed unit
  double fixedMonthly; // fixed charge per month
  double advance; // monthly advance payment
  double factor; // multiplies readings (for example m3 -> kWh)
  String unit; // label of the displayed unit, empty = meter unit
  String billStart; // yyyy-MM-dd, start of the billing year
  EnergyCfg({
    this.rate = 0,
    this.fixedMonthly = 0,
    this.advance = 0,
    this.factor = 1,
    this.unit = '',
    this.billStart = '',
  });

  factory EnergyCfg.fromJson(Map<String, dynamic> j) => EnergyCfg(
        rate: (j['rate'] as num?)?.toDouble() ?? 0,
        fixedMonthly: (j['fixed'] as num?)?.toDouble() ?? 0,
        advance: (j['advance'] as num?)?.toDouble() ?? 0,
        factor: (j['factor'] as num?)?.toDouble() ?? 1,
        unit: (j['unit'] as String?) ?? '',
        billStart: (j['bill_start'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
        'rate': rate,
        'fixed': fixedMonthly,
        'advance': advance,
        'factor': factor,
        'unit': unit,
        'bill_start': billStart,
      };
}

DateTime dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Units used on each day. The use between two readings is spread evenly over
/// the days in between. Negative steps and meter replacements are skipped.
Map<DateTime, double> dailyUse(List<EnergyReading> points, {double factor = 1}) {
  final pts = [...points]..sort((a, b) => a.date.compareTo(b.date));
  final out = <DateTime, double>{};
  for (var i = 1; i < pts.length; i++) {
    final days = pts[i].date.difference(pts[i - 1].date).inDays;
    final delta = pts[i].value - pts[i - 1].value;
    if (days <= 0 || delta < 0 || pts[i].replaced) continue;
    final per = delta / days * factor;
    for (var k = 1; k <= days; k++) {
      final d = pts[i - 1].date.add(Duration(days: k));
      out[d] = (out[d] ?? 0) + per;
    }
  }
  return out;
}

Map<DateTime, double> addDaily(Map<DateTime, double> a, Map<DateTime, double> b) {
  final out = Map<DateTime, double>.from(a);
  b.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
  return out;
}

enum EnergyPeriod { day, week, month, quarter, year }

class Bucket {
  final DateTime start;
  final DateTime endExclusive;
  final double value;
  const Bucket(this.start, this.endExclusive, this.value);
  int get days => endExclusive.difference(start).inDays;
}

double sumRange(Map<DateTime, double> daily, DateTime start, DateTime endExclusive) {
  double s = 0;
  var d = start;
  while (d.isBefore(endExclusive)) {
    s += daily[d] ?? 0;
    d = d.add(const Duration(days: 1));
  }
  return s;
}

DateTime _bucketStart(EnergyPeriod p, DateTime today, int back) {
  switch (p) {
    case EnergyPeriod.day:
      return today.subtract(Duration(days: back));
    case EnergyPeriod.week:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return monday.subtract(Duration(days: 7 * back));
    case EnergyPeriod.month:
      return DateTime.utc(today.year, today.month - back, 1);
    case EnergyPeriod.quarter:
      final q = ((today.month - 1) ~/ 3) * 3 + 1;
      return DateTime.utc(today.year, q - 3 * back, 1);
    case EnergyPeriod.year:
      return DateTime.utc(today.year - back, 1, 1);
  }
}

DateTime _bucketEnd(EnergyPeriod p, DateTime start) {
  switch (p) {
    case EnergyPeriod.day:
      return start.add(const Duration(days: 1));
    case EnergyPeriod.week:
      return start.add(const Duration(days: 7));
    case EnergyPeriod.month:
      return DateTime.utc(start.year, start.month + 1, 1);
    case EnergyPeriod.quarter:
      return DateTime.utc(start.year, start.month + 3, 1);
    case EnergyPeriod.year:
      return DateTime.utc(start.year + 1, 1, 1);
  }
}

int bucketCount(EnergyPeriod p) {
  switch (p) {
    case EnergyPeriod.day:
      return 14;
    case EnergyPeriod.week:
      return 12;
    case EnergyPeriod.month:
      return 12;
    case EnergyPeriod.quarter:
      return 8;
    case EnergyPeriod.year:
      return 5;
  }
}

/// Oldest first, the last one is the running period that contains [today].
List<Bucket> buildBuckets(Map<DateTime, double> daily, EnergyPeriod p, DateTime today) {
  final n = bucketCount(p);
  final out = <Bucket>[];
  for (var back = n - 1; back >= 0; back--) {
    final s = _bucketStart(p, today, back);
    final e = _bucketEnd(p, s);
    out.add(Bucket(s, e, sumRange(daily, s, e)));
  }
  return out;
}

double? changePct(double now, double before) {
  if (before <= 0) return null;
  return (now - before) / before * 100;
}

/// Average use per weekday (index 0 = Monday) over the last [days] days.
List<double> weekdayAverage(Map<DateTime, double> daily, DateTime today, {int days = 90}) {
  final sum = List<double>.filled(7, 0);
  final cnt = List<int>.filled(7, 0);
  for (var i = 0; i < days; i++) {
    final d = today.subtract(Duration(days: i));
    final v = daily[d];
    if (v == null) continue;
    sum[d.weekday - 1] += v;
    cnt[d.weekday - 1]++;
  }
  return [for (var i = 0; i < 7; i++) cnt[i] == 0 ? 0 : sum[i] / cnt[i]];
}

/// Average use per calendar month (index 0 = January) over all data.
List<double> monthAverage(Map<DateTime, double> daily) {
  final perMonth = <String, double>{};
  daily.forEach((d, v) {
    final k = '${d.year}-${d.month}';
    perMonth[k] = (perMonth[k] ?? 0) + v;
  });
  final sum = List<double>.filled(12, 0);
  final cnt = List<int>.filled(12, 0);
  perMonth.forEach((k, v) {
    final m = int.parse(k.split('-')[1]) - 1;
    sum[m] += v;
    cnt[m]++;
  });
  return [for (var i = 0; i < 12; i++) cnt[i] == 0 ? 0 : sum[i] / cnt[i]];
}

/// Use per month for one year (index 0 = January).
List<double> yearMonths(Map<DateTime, double> daily, int year) {
  return [
    for (var m = 1; m <= 12; m++)
      sumRange(daily, DateTime.utc(year, m, 1), DateTime.utc(year, m + 1, 1)),
  ];
}

double costOf(EnergyCfg c, double units, int days) =>
    units * c.rate + c.fixedMonthly * days / 30.4375;

class Billing {
  final DateTime start;
  final int daysSoFar;
  final double units;
  final double costSoFar;
  final double advancePaid;
  final double balanceSoFar; // positive = you owe more
  final double projectedYearCost;
  final double projectedBalance;
  final double suggestedAdvance;
  const Billing(this.start, this.daysSoFar, this.units, this.costSoFar, this.advancePaid,
      this.balanceSoFar, this.projectedYearCost, this.projectedBalance, this.suggestedAdvance);
}

/// Billing year that contains [today]; null when no start date is set.
Billing? billingFor(EnergyCfg c, Map<DateTime, double> daily, DateTime today) {
  if (c.billStart.isEmpty) return null;
  final s = DateTime.tryParse(c.billStart);
  if (s == null) return null;
  var start = DateTime.utc(today.year, s.month, s.day);
  if (start.isAfter(today)) start = DateTime.utc(today.year - 1, s.month, s.day);
  final days = today.difference(start).inDays + 1;
  final units = sumRange(daily, start, today.add(const Duration(days: 1)));
  final cost = costOf(c, units, days);
  final paid = c.advance * days / 30.4375;
  final yearCost = days <= 0 ? 0.0 : cost / days * 365;
  return Billing(start, days, units, cost, paid, cost - paid, yearCost,
      yearCost - c.advance * 12, yearCost / 12);
}
