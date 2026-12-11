import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  static const String _keyThemeMode = 'snapmedia_theme_mode';
  static const String _keyWifiOnly = 'snapmedia_wifi_only';
  static const String _keyMaxConcurrent = 'snapmedia_max_concurrent';
  static const String _keySpeedLimitKbps = 'snapmedia_speed_limit_kbps';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.dark;
  bool _wifiOnly = false;
  int _maxConcurrentDownloads = 2;
  int _speedLimitKbps = 0;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get wifiOnly => _wifiOnly;
  int get maxConcurrentDownloads => _maxConcurrentDownloads;
  int get speedLimitKbps => _speedLimitKbps;

  Future<void> init([SharedPreferences? prefs]) async {
    _prefs = prefs ?? await SharedPreferences.getInstance();

    final themeStr = _prefs?.getString(_keyThemeMode);
    _themeMode = themeStr == 'light' ? ThemeMode.light : ThemeMode.dark;

    _wifiOnly = _prefs?.getBool(_keyWifiOnly) ?? false;
    _maxConcurrentDownloads =
        (_prefs?.getInt(_keyMaxConcurrent) ?? 2).clamp(1, 4);
    _speedLimitKbps = _prefs?.getInt(_keySpeedLimitKbps) ?? 0;

    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _prefs?.setString(
      _keyThemeMode,
      mode == ThemeMode.light ? 'light' : 'dark',
    );
    notifyListeners();
  }

  Future<void> toggleThemeMode() async {
    await setThemeMode(isDarkMode ? ThemeMode.light : ThemeMode.dark);
  }

  Future<void> setWifiOnly(bool value) async {
    _wifiOnly = value;
    await _prefs?.setBool(_keyWifiOnly, value);
    notifyListeners();
  }

  Future<void> setMaxConcurrentDownloads(int count) async {
    _maxConcurrentDownloads = count.clamp(1, 4);
    await _prefs?.setInt(_keyMaxConcurrent, _maxConcurrentDownloads);
    notifyListeners();
  }

  Future<void> setSpeedLimitKbps(int kbps) async {
    _speedLimitKbps = kbps;
    await _prefs?.setInt(_keySpeedLimitKbps, kbps);
    notifyListeners();
  }

}
