import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/scan/parse.dart';

/// A line at row [y] starting at [x].
OcrLine l(String t, double x, double y, {double h = 20}) =>
    OcrLine(t, x, y, x + t.length * 10, y + h);

void main() {
  test('dates are read day first', () {
    expect(findDate('Date: 05/01/2027')!.date, DateTime(2027, 1, 5));
    expect(findDate('7-Feb-26 POS')!.date, DateTime(2026, 2, 7));
    expect(findDate('2026-12-31')!.date, DateTime(2026, 12, 31));
    expect(findDate('31/02/2026'), isNull);
    expect(findDate('Invoice 12345'), isNull);
  });

  test('receipt total, store and date', () {
    final d = parseReceipt([
      l('AL FATAH MART', 100, 0),
      l('Date 12-12-2026', 0, 40),
      l('Rice 5kg', 0, 80), l('1,850.00', 300, 80),
      l('Sub Total', 0, 120), l('2,450.00', 300, 120),
      l('Grand Total', 0, 160), l('2,499.00', 300, 161),
      l('Cash', 0, 200), l('3,000.00', 300, 200),
    ]);
    expect(d.store, 'AL FATAH MART');
    expect(d.total, 2499);
    expect(d.totalSure, true);
    expect(d.date, DateTime(2026, 12, 12));
    expect(d.category, 'food');
  });

  test('warranty card', () {
    final d = parseWarranty([
      l('City Electronics', 0, 0),
      l('Dawlance Refrigerator', 0, 40),
      l('Serial No: DW12345678', 0, 80),
      l('2 Years Warranty', 0, 120),
      l('Purchase date 03/11/2026', 0, 160),
    ]);
    expect(d.brand, 'Dawlance');
    expect(d.item, 'Refrigerator');
    expect(d.serial, 'DW12345678');
    expect(d.months, 24);
    expect(d.date, DateTime(2026, 11, 3));
  });

  List<OcrLine> row(double y, String date, String desc, String amount, String bal,
          {double amountX = 500}) =>
      [l(date, 0, y), l(desc, 150, y), l(amount, amountX, y), l(bal, 800, y)];

  test('statement direction comes from the running balance', () {
    final e = parseStatement([
      [
        l('Opening Balance', 0, 0), l('10,000.00', 800, 0),
        ...row(40, '01/12/2026', 'SALARY NOV', '50,000.00', '60,000.00'),
        ...row(80, '02/12/2026', 'PSO PETROL', '5,000.00', '55,000.00'),
        l('Closing Balance', 0, 120), l('55,000.00', 800, 120),
      ]
    ]);
    expect(e.length, 2);
    expect(e[0].income, true);
    expect(e[0].checked, true);
    expect(e[1].income, false);
    expect(e[1].amount, 5000);
    expect(e[1].description, 'PSO PETROL');
    expect(guessExpenseCat(e[1].description), 'fuel');
  });

  test('statement listed newest first', () {
    final e = parseStatement([
      [
        ...row(40, '03/12/2026', 'ATM', '2,000.00', '53,000.00'),
        ...row(80, '02/12/2026', 'TRANSFER', '5,000.00', '55,000.00'),
        ...row(120, '01/12/2026', 'SALARY', '50,000.00', '60,000.00'),
      ]
    ]);
    expect(e[0].income, false);
    expect(e[0].checked, true);
    expect(e[1].income, false);
    // The oldest row has nothing to compare with, so it is flagged.
    expect(e[2].income, true);
    expect(e[2].checked, false);
  });

  test('statement without balances uses the debit and credit columns', () {
    final e = parseStatement([
      [
        l('Date', 0, 0), l('Debit', 450, 0), l('Credit', 650, 0),
        l('01/12/2026', 0, 40), l('SHOP', 150, 40), l('750.00', 440, 40),
        l('02/12/2026', 0, 80), l('ABC', 150, 80), l('900.00', 650, 80),
      ]
    ]);
    expect(e.map((x) => x.income).toList(), [false, true]);
    expect(e.every((x) => !x.checked), true);
  });

  test('meter reading prefers a value just above the last one', () {
    final v = meterCandidates([
      l('220V 50Hz', 0, 0),
      l('3200 imp/kWh', 0, 30),
      l('0 4 8 2 7', 0, 70, h: 60),
      l('Meter No 7788123', 0, 150),
    ], previous: 4700, meterNo: '7788123');
    expect(v.first, 4827);
    expect(v, isNot(contains(7788123)));
  });

  test('framed meter digits, red ones are decimals', () {
    // Eight digits from x=0 to x=160, red from x=100.
    final lines = [const OcrLine('0 0 0 8 0 0 9 9', 0, 0, 160, 40)];
    expect(stripReading(lines, redStart: 100), 80.099);
    expect(stripReading(lines), 80099);
    expect(stripReading([const OcrLine('12345.6 kWh', 0, 0, 100, 40)]), 12345.6);
  });
}
