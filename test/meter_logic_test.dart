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

  test('guess meter type from printed words', () {
    expect(guessMeterType('LESCO\nkWh\n230V 50Hz\n01234.5'), 'electricity');
    expect(guessMeterType('SNGPL GAS METER G4 m3/h'), 'gas');
    expect(guessMeterType('WASA water meter DN15 m3'), 'water');
    expect(guessMeterType('12345'), isNull);
  });

  test('match registered meter by number with OCR slips', () {
    const meters = [MeterRef(1, 'AB123456'), MeterRef(2, '99887766')];
    expect(matchMeterId('serial A8I23456 kWh', meters), 1); // B->8, I->1 folds
    expect(matchMeterId('no serial here', meters), isNull);
    expect(matchMeterId('No 99887766', meters), 2);
  });

  test('reading candidates', () {
    final c = readingCandidates('kWh\n0 1 2 3 4\nSN 99887766', excludeDigits: {'99887766'});
    expect(c.contains(1234), isTrue);
    expect(c.contains(99887766), isFalse);
    final ranked = readingCandidates('00500\n01234', lastValue: 1000);
    expect(ranked.first, 1234);
  });
}
