import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/planner.dart';

void main() {
  Task t(DateTime start, int every, String unit) =>
      Task(1, 'x', '', start, every, unit, 'home');

  test('monthly task clamps to month end', () {
    final task = t(DateTime(2026, 1, 31), 1, 'month');
    final d = taskOccurrences(task, DateTime(2026, 1, 1), DateTime(2026, 4, 30));
    expect(d, [
      DateTime(2026, 1, 31),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
      DateTime(2026, 4, 30),
    ]);
  });

  test('weekly task inside a week', () {
    final task = t(DateTime(2026, 12, 1), 1, 'week'); // Tuesday
    final d = taskOccurrences(task, DateTime(2026, 12, 7), DateTime(2026, 12, 13));
    expect(d, [DateTime(2026, 12, 8)]);
  });

  test('one-off and far-future queries', () {
    final once = t(DateTime(2026, 12, 10), 0, 'month');
    expect(taskOccurrences(once, DateTime(2026, 12, 1), DateTime(2026, 12, 31)).length, 1);
    expect(taskOccurrences(once, DateTime(2027, 1, 1), DateTime(2027, 1, 31)), isEmpty);
    final yearly = t(DateTime(2020, 3, 5), 1, 'year');
    expect(taskOccurrences(yearly, DateTime(2026, 1, 1), DateTime(2026, 12, 31)),
        [DateTime(2026, 3, 5)]);
    final every6 = t(DateTime(2024, 1, 15), 6, 'month');
    expect(taskOccurrences(every6, DateTime(2026, 1, 1), DateTime(2026, 12, 31)),
        [DateTime(2026, 1, 15), DateTime(2026, 7, 15)]);
  });

  test('next occurrence and presets', () {
    final task = t(DateTime(2026, 1, 10), 1, 'month');
    expect(nextOccurrence(task, DateTime(2026, 12, 11)), DateTime(2027, 1, 10));
    expect(nextOccurrence(t(DateTime(2026, 1, 1), 0, 'month'), DateTime(2026, 6, 1)), isNull);
    expect(repeatPreset(12, 'month'), 'yearly');
    expect(repeatPreset(1, 'year'), 'yearly');
    expect(repeatPreset(24, 'month'), 'y2');
    expect(repeatPreset(5, 'day'), 'custom');
    expect(repeatPreset(0, 'month'), 'once');
  });

  test('week starts on Monday', () {
    expect(weekStart(DateTime(2026, 12, 9)), DateTime(2026, 12, 7)); // Wed -> Mon
    expect(weekStart(DateTime(2026, 12, 13)), DateTime(2026, 12, 7)); // Sun -> Mon
  });
}
