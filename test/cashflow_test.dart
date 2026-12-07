import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/cashflow.dart';

void main() {
  final now = DateTime(2026, 12, 7);

  test('week has 7 daily points and puts amounts on the right day', () {
    final rows = [
      {'date': '2026-12-07', 'type': 'income', 'amount': 1000},
      {'date': '2026-12-07', 'type': 'expense', 'amount': 250.5},
      {'date': '2026-12-01', 'type': 'expense', 'amount': 40},
      {'date': '2026-11-30', 'type': 'expense', 'amount': 999}, // outside the week
    ];
    final p = buildFlow(rows, FlowRange.week, now);
    expect(p.length, 7);
    expect(p.first.start, DateTime(2026, 12, 1));
    expect(p.first.expense, 40);
    expect(p.last.income, 1000);
    expect(p.last.expense, 250.5);
    expect(p.last.net, 749.5);
  });

  test('month has 30 daily points', () {
    final p = buildFlow([], FlowRange.month, now);
    expect(p.length, 30);
    expect(p.last.start, DateTime(2026, 12, 7));
    expect(p.first.start, DateTime(2026, 11, 8));
  });

  test('6 months and year group by month across a year boundary', () {
    final rows = [
      {'date': '2026-07-15', 'type': 'income', 'amount': 10},
      {'date': '2026-12-31', 'type': 'income', 'amount': 5},
      {'date': '2025-12-31', 'type': 'income', 'amount': 7}, // before the 12 month window
      {'date': '2026-01-02', 'type': 'expense', 'amount': 3},
    ];
    final six = buildFlow(rows, FlowRange.sixMonths, now);
    expect(six.length, 6);
    expect(six.first.start, DateTime(2026, 7, 1));
    expect(six.first.income, 10);
    expect(six.last.income, 5);
    final year = buildFlow(rows, FlowRange.year, now);
    expect(year.length, 12);
    expect(year.first.start, DateTime(2026, 1, 1));
    expect(year.first.expense, 3);
    expect(year.fold<double>(0, (a, b) => a + b.income), 15);
    final jan = buildFlow(rows, FlowRange.year, DateTime(2026, 1, 20));
    expect(jan.first.start, DateTime(2025, 2, 1));
    expect(jan.fold<double>(0, (a, b) => a + b.income), 7);
  });

  test('summary', () {
    final s = summarize([
      FlowPoint(DateTime(2026, 1, 1), income: 200, expense: 50),
      FlowPoint(DateTime(2026, 2, 1), income: 100, expense: 150),
    ]);
    expect(s.income, 300);
    expect(s.expense, 200);
    expect(s.net, 100);
    expect(s.savedPct, closeTo(33.33, 0.01));
    expect(s.avg, 50);
  });

  test('nice axis steps and compact numbers', () {
    expect(niceStep(0.3), 0.5);
    expect(niceStep(7), 10);
    expect(niceStep(120), 200);
    expect(compactNum(1500), '1.5k');
    expect(compactNum(2000000), '2M');
    expect(compactNum(-3200), '-3.2k');
    expect(compactNum(42), '42');
  });
}
