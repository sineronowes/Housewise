import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide settings (language) kept in local storage.
class AppState extends ChangeNotifier {
  String lang = 'en';
  String freq = 'weekly'; // meter reading frequency: weekly, fortnightly, monthly
  late SharedPreferences prefs;

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    lang = prefs.getString('lang') ?? 'en';
    freq = prefs.getString('freq') ?? 'weekly';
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
