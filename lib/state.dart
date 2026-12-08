import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'currencies.dart';

/// App-wide settings (language) kept in local storage.
class AppState extends ChangeNotifier {
  String lang = 'en';
  String freq = 'weekly'; // meter reading frequency: weekly, fortnightly, monthly
  String currency = 'PKR'; // ISO code of the currency shown everywhere
  int reminderMinutes = 480; // time of day for task reminders (minutes after midnight)
  bool saveDirAsked = false; // first-run folder prompt already shown
  String saveDir = ''; // default folder for backups and exports ('' = ask each time)
  late SharedPreferences prefs;

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    lang = prefs.getString('lang') ?? 'en';
    freq = prefs.getString('freq') ?? 'weekly';
    currency = prefs.getString('currency') ?? 'PKR';
    reminderMinutes = prefs.getInt('reminder_min') ?? 480;
    saveDir = prefs.getString('save_dir') ?? '';
    saveDirAsked = prefs.getBool('save_dir_asked') ?? false;
  }

  Future<void> markSaveDirAsked() async {
    saveDirAsked = true;
    await prefs.setBool('save_dir_asked', true);
  }

  Future<void> setSaveDir(String d) async {
    saveDir = d;
    await prefs.setString('save_dir', d);
    notifyListeners();
  }

  Future<void> setReminderMinutes(int m) async {
    reminderMinutes = m;
    await prefs.setInt('reminder_min', m);
    notifyListeners();
  }

  String get currencySymbol => currencyByCode(currency).symbol;

  Future<void> setCurrency(String code) async {
    currency = code;
    await prefs.setString('currency', code);
    notifyListeners();
  }

  int get freqDays => freq == 'monthly' ? 30 : (freq == 'fortnightly' ? 14 : 7);

  Future<void> setFreq(String f) async {
    freq = f;
    await prefs.setString('freq', f);
    notifyListeners();
  }

  Future<void> setLang(String l) async {
    lang = l;
    await prefs.setString('lang', l);
    notifyListeners();
  }
}

final AppState app = AppState();
