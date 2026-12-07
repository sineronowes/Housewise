import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/meter_logic.dart';

void main() {
  test('consumption trend: rate per week and change', () {
    final pts = [
      ReadingPoint.fromIso('2026-11-01', 1000),
      ReadingPoint.fromIso('2026-11-08', 1070), // 10/day
      ReadingPoint.fromIso('2026-11-15', 1154), // 12/day
    ];
    final c = consumptionTrend(pts)!;
    expect(c.perWeek, closeTo(84, 1e-9));
    expect(c.prevPerWeek, closeTo(70, 1e-9));
    expect(c.changePct, closeTo(20, 1e-9));
    expect(c.lastDelta, 84);
    expect(c.lastDays, 7);
  });

  test('consumption trend works with monthly readings and needs 2 points', () {
    expect(consumptionTrend([ReadingPoint.fromIso('2026-11-01', 5)]), isNull);
    final c = consumptionTrend([
      ReadingPoint.fromIso('2026-10-01', 100),
      ReadingPoint.fromIso('2026-11-01', 400), // 31 days
    ])!;
    expect(c.perWeek, closeTo(300 / 31 * 7, 1e-9));
    expect(c.changePct, isNull);
  });

  test('meter reset is skipped', () {
    final c = consumptionTrend([
      ReadingPoint.fromIso('2026-11-01', 9990),
      ReadingPoint.fromIso('2026-11-08', 10),
    ]);
    expect(c, isNull);
  });
}
