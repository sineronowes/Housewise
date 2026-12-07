import 'db.dart';
import 'meter_logic.dart';
import 'state.dart';

class MeterSummary {
  final DbRow meter;
  final DbRow? latest;
  final Consumption? trend;
  final bool due;
  const MeterSummary(this.meter, this.latest, this.trend, this.due);

  int get id => (meter['id'] as num).toInt();
  String get name => meter['name'] as String;
  String get type => meter['type'] as String;
  String get unit => (meter['unit'] as String?) ?? '';
  double? get latestValue =>
      latest == null ? null : (latest!['value'] as num).toDouble();
}

/// Latest reading, weekly consumption trend and "reading due" flag for every meter.
Future<List<MeterSummary>> loadMeterSummaries() async {
  final meters = await Db.meters();
  final all = await Db.readings();
  final byMeter = <int, List<DbRow>>{};
  for (final r in all) {
    byMeter.putIfAbsent((r['meter_id'] as num).toInt(), () => []).add(r);
  }
  final now = DateTime.now();
  final today = DateTime.utc(now.year, now.month, now.day);
  final result = <MeterSummary>[];
  for (final m in meters) {
    final id = (m['id'] as num).toInt();
    final rows = byMeter[id] ?? const <DbRow>[];
    final latest = rows.isEmpty ? null : rows.first; // newest first
    final points = [
      for (final r in rows)
        ReadingPoint.fromIso(r['date'] as String, (r['value'] as num).toDouble()),
    ];
    bool due = true;
    if (latest != null) {
      final last = ReadingPoint.fromIso(latest['date'] as String, 0).date;
      due = today.difference(last).inDays >= app.freqDays;
    }
    result.add(MeterSummary(m, latest, consumptionTrend(points), due));
  }
  return result;
}
