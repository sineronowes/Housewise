import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'db.dart';
import 'planner.dart';
import 'state.dart';
import 'util.dart';

/// Local (offline) reminders for tasks: the day before, on the day, or both.
class Notifier {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _busy = false;
  static bool _again = false;

  static Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _ready = true;
    } catch (_) {}
  }

  /// Asks Android 13+ for permission to show notifications.
  static Future<bool> ensurePermission() async {
    await init();
    if (!_ready) return false;
    try {
      final a = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await a?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Re-plans every pending reminder from the current tasks. Cheap enough to call after any change.
  static Future<void> refresh() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      await init();
      if (!_ready) return;
      do {
        _again = false;
        await _plan();
      } while (_again);
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  static Future<void> _plan() async {
    final tasks = await loadTasks();
    final done = await Db.taskDoneSet();
    final now = DateTime.now();
    final today = dateOnly(now);
    final h = app.reminderMinutes ~/ 60;
    final m = app.reminderMinutes % 60;
    final en = app.lang == 'en';
    final plan = <({DateTime when, String title, String body})>[];
    for (final t in tasks) {
      if (t.remind == 'none') continue;
      final days = taskOccurrences(t, today, today.add(const Duration(days: 400)));
      for (final d in days) {
        if (done.contains('${t.id}|${isoDate(d)}')) continue;
        if (t.remind == 'same' || t.remind == 'both') {
          plan.add((
            when: DateTime(d.year, d.month, d.day, h, m),
            title: t.title,
            body: en ? 'Due today' : 'آج کرنا ہے',
          ));
        }
        if (t.remind == 'before' || t.remind == 'both') {
          plan.add((
            when: DateTime(d.year, d.month, d.day - 1, h, m),
            title: t.title,
            body: en ? 'Due tomorrow' : 'کل کرنا ہے',
          ));
        }
      }
    }
    final limit = now.add(const Duration(seconds: 30));
    final future = [for (final x in plan) if (x.when.isAfter(limit)) x];
    future.sort((a, b) => a.when.compareTo(b.when));
    await _plugin.cancelAll();
    final utc = tz.getLocation('UTC');
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'task_reminders',
        en ? 'Task reminders' : 'کاموں کی یاددہانی',
        channelDescription: en ? 'Reminders for your tasks' : 'آپ کے کاموں کی یاددہانی',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    for (var i = 0; i < future.length && i < 60; i++) {
      final x = future[i];
      await _plugin.zonedSchedule(
        id: i,
        title: x.title,
        body: x.body,
        scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(
            utc, x.when.millisecondsSinceEpoch),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
