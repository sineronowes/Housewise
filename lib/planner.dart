import 'package:flutter/material.dart';

import 'db.dart';
import 'util.dart';

/// Date without time (local).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int daysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;

class Task {
  final int id;
  final String title;
  final String details;
  final DateTime start;
  final int every; // 0 = once
  final String unit; // day | week | month | year
  final String cat;
  final String remind; // none | same | before | both
  const Task(this.id, this.title, this.details, this.start, this.every, this.unit, this.cat,
      [this.remind = 'none']);

  factory Task.fromRow(DbRow r) => Task(
        (r['id'] as num).toInt(),
        (r['title'] as String?) ?? '',
        (r['details'] as String?) ?? '',
        dateOnly(DateTime.parse(r['start'] as String)),
        ((r['every'] as num?) ?? 0).toInt(),
        (r['unit'] as String?) ?? 'month',
        (r['cat'] as String?) ?? 'home',
        (r['remind'] as String?) ?? 'none',
      );

  /// Step between occurrences in months (month/year units), or 0 for day/week.
  int get stepMonths {
    if (unit == 'month') return every;
    if (unit == 'year') return every * 12;
    return 0;
  }

  int get stepDays => unit == 'week' ? 7 * every : (unit == 'day' ? every : 0);
}

/// The k-th occurrence (k = 0 is the first date).
DateTime nthOccurrence(Task t, int k) {
  if (t.every <= 0 || k == 0) return t.start;
  if (t.stepMonths > 0) {
    final total = t.start.month - 1 + k * t.stepMonths;
    final y = t.start.year + total ~/ 12;
    final m = total % 12 + 1;
    final d = t.start.day > daysInMonth(y, m) ? daysInMonth(y, m) : t.start.day;
    return DateTime(y, m, d);
  }
  return DateTime(t.start.year, t.start.month, t.start.day + k * t.stepDays);
}

/// All dates of [t] between [from] and [to] (inclusive).
List<DateTime> taskOccurrences(Task t, DateTime from, DateTime to) {
  final f = dateOnly(from);
  final e = dateOnly(to);
  final out = <DateTime>[];
  if (t.every <= 0) {
    if (!t.start.isBefore(f) && !t.start.isAfter(e)) out.add(t.start);
    return out;
  }
  var k = 0;
  if (f.isAfter(t.start)) {
    if (t.stepMonths > 0) {
      final diff = (f.year - t.start.year) * 12 + f.month - t.start.month;
      k = diff ~/ t.stepMonths - 1;
    } else {
      k = f.difference(t.start).inDays ~/ t.stepDays - 1;
    }
    if (k < 0) k = 0;
  }
  for (var i = 0; i < 1500; i++, k++) {
    final d = nthOccurrence(t, k);
    if (d.isAfter(e)) break;
    if (!d.isBefore(f)) out.add(d);
  }
  return out;
}

/// Next occurrence on or after [from], or null for a one-off task in the past.
DateTime? nextOccurrence(Task t, DateTime from) {
  final f = dateOnly(from);
  if (t.every <= 0) return t.start.isBefore(f) ? null : t.start;
  final l = taskOccurrences(t, f, DateTime(f.year + 30, f.month, f.day));
  return l.isEmpty ? null : l.first;
}

/// Preset key for a repeat rule, or "custom".
String repeatPreset(int every, String unit) {
  if (every <= 0) return 'once';
  if (unit == 'week' && every == 1) return 'weekly';
  if (unit == 'week' && every == 2) return 'biweekly';
  final months = unit == 'month' ? every : (unit == 'year' ? every * 12 : 0);
  if (months == 1) return 'monthly';
  if (months == 3) return 'm3';
  if (months == 6) return 'm6';
  if (months == 12) return 'yearly';
  if (months == 24) return 'y2';
  return 'custom';
}

(int, String) presetRule(String key) {
  switch (key) {
    case 'once':
      return (0, 'month');
    case 'weekly':
      return (1, 'week');
    case 'biweekly':
      return (2, 'week');
    case 'monthly':
      return (1, 'month');
    case 'm3':
      return (3, 'month');
    case 'm6':
      return (6, 'month');
    case 'yearly':
      return (1, 'year');
    case 'y2':
      return (2, 'year');
  }
  return (1, 'month');
}

enum EventKind { task, bill, warranty, receipt }

class CalEvent {
  final DateTime date;
  final EventKind kind;
  final String title; // task name, item name or receipt title
  final String key; // bill type (translation key) for bills
  final String sub; // extra line (details / note)
  final String cat;
  final bool done;
  final int? taskId;
  const CalEvent({
    required this.date,
    required this.kind,
    required this.title,
    this.key = '',
    this.sub = '',
    this.cat = '',
    this.done = false,
    this.taskId,
  });

  bool get canTick => kind == EventKind.task;
}

Color kindColor(EventKind k) {
  switch (k) {
    case EventKind.task:
      return const Color(0xFFD9B36B);
    case EventKind.bill:
      return const Color(0xFF35D0F0);
    case EventKind.warranty:
      return const Color(0xFF3DDC97);
    case EventKind.receipt:
      return const Color(0xFFF0A24B);
  }
}

IconData taskIcon(String cat) {
  switch (cat) {
    case 'bills':
      return Icons.receipt_long;
    case 'car':
      return Icons.directions_car;
    case 'home':
      return Icons.home_repair_service;
    case 'family':
      return Icons.family_restroom;
    case 'money':
      return Icons.savings;
    case 'health':
      return Icons.favorite;
    case 'docs':
      return Icons.badge;
    case 'self':
      return Icons.person;
  }
  return Icons.task_alt;
}

const List<String> taskCats = [
  'home', 'bills', 'car', 'money', 'family', 'health', 'docs', 'self'
];

Future<List<Task>> loadTasks() async {
  final rows = await Db.tasks();
  return [for (final r in rows) Task.fromRow(r)];
}

/// Everything that happens between [from] and [to]: tasks, bills, warranties, receipt reminders.
/// With [overdueDays] > 0 it also returns unfinished tasks and unpaid bills of the days before [from].
Future<List<CalEvent>> loadEvents(DateTime from, DateTime to,
    {int overdueDays = 0}) async {
  final f = dateOnly(from);
  final e = dateOnly(to);
  final scanFrom = overdueDays > 0 ? f.subtract(Duration(days: overdueDays)) : f;
  final today = dateOnly(DateTime.now());
  final tasks = await loadTasks();
  final doneSet = await Db.taskDoneSet();
  final out = <CalEvent>[];
  for (final t in tasks) {
    for (final d in taskOccurrences(t, scanFrom, e)) {
      final done = doneSet.contains('${t.id}|${isoDate(d)}');
      if (d.isBefore(f) && (done || !d.isBefore(today))) continue;
      out.add(CalEvent(
        date: d,
        kind: EventKind.task,
        title: t.title,
        sub: t.details,
        cat: t.cat,
        done: done,
        taskId: t.id,
      ));
    }
  }
  DateTime? parse(Object? v) {
    final s = v as String?;
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  for (final b in await Db.bills()) {
    final d = parse(b['due']);
    if (d == null) continue;
    final day = dateOnly(d);
    final paid = (b['paid'] as num).toInt() == 1;
    final inRange = !day.isBefore(f) && !day.isAfter(e);
    final overdue = day.isBefore(f) && !paid && !day.isBefore(scanFrom) && overdueDays > 0;
    if (!inRange && !overdue) continue;
    out.add(CalEvent(
      date: day,
      kind: EventKind.bill,
      title: '',
      key: (b['type'] as String?) ?? '',
      done: paid,
    ));
  }
  for (final w in await Db.warranties()) {
    final d = parse(w['expiry']);
    if (d == null) continue;
    final day = dateOnly(d);
    if (day.isBefore(f) || day.isAfter(e)) continue;
    out.add(CalEvent(
        date: day, kind: EventKind.warranty, title: '${w['item']}'));
  }
  for (final r in await Db.receipts()) {
    final d = parse(r['remind']);
    if (d == null) continue;
    final day = dateOnly(d);
    if (day.isBefore(f) || day.isAfter(e)) continue;
    out.add(CalEvent(
        date: day,
        kind: EventKind.receipt,
        title: '${r['title']}',
        sub: (r['store'] as String?) ?? ''));
  }
  out.sort((a, b) {
    final c = a.date.compareTo(b.date);
    if (c != 0) return c;
    if (a.done != b.done) return a.done ? 1 : -1; // finished items sink to the bottom
    return a.kind.index.compareTo(b.kind.index);
  });
  return out;
}

/// Monday of the week containing [d].
DateTime weekStart(DateTime d) {
  final x = dateOnly(d);
  return DateTime(x.year, x.month, x.day - (x.weekday - 1));
}
