import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _keyNotifications = 'notifications_enabled';
  static const String _keyAutoUpdate = 'auto_update_enabled';
  static const String _keyAnalysisPeriod = 'analysis_period';
  static const String _keyEnabledPrizes = 'enabled_prizes';

  static const List<String> allPrizeRanks = ['1st', '2nd', '3rd', '4th', '5th', 'Cons'];

  static Future<bool> isNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyNotifications) ?? true;
  }

  static Future<void> setNotificationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifications, value);
  }

  static Future<bool> isAutoUpdateEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAutoUpdate) ?? true;
  }

  static Future<void> setAutoUpdateEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoUpdate, value);
  }

  static Future<String> getAnalysisPeriod() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAnalysisPeriod) ?? 'all';
  }

  static Future<void> setAnalysisPeriod(String period) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAnalysisPeriod, period);
  }

  static Future<List<String>> getEnabledPrizes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyEnabledPrizes) ?? List.from(allPrizeRanks);
  }

  static Future<void> setEnabledPrizes(List<String> prizes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyEnabledPrizes, prizes);
  }
}
