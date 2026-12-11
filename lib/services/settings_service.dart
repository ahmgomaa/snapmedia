import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/site_bookmark.dart';
import 'curated_catalog.dart';

class SettingsService extends ChangeNotifier {
  static const String _keyThemeMode = 'snapmedia_theme_mode';
  static const String _keyWifiOnly = 'snapmedia_wifi_only';
  static const String _keyMaxConcurrent = 'snapmedia_max_concurrent';
  static const String _keySpeedLimitKbps = 'snapmedia_speed_limit_kbps';
  static const String _keyCustomBookmarks = 'snapmedia_custom_bookmarks';
  static const String _keySearchHistory = 'snapmedia_search_history';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.dark;
  bool _wifiOnly = false;
  int _maxConcurrentDownloads = 2;
  int _speedLimitKbps = 0;
  List<SiteBookmark> _customBookmarks = [];
  List<String> _searchHistory = [];

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get wifiOnly => _wifiOnly;
  int get maxConcurrentDownloads => _maxConcurrentDownloads;
  int get speedLimitKbps => _speedLimitKbps;
  List<SiteBookmark> get customBookmarks => List.unmodifiable(_customBookmarks);
  List<SiteBookmark> get allBookmarks => [
        ...CuratedCatalog.builtInBookmarks,
        ..._customBookmarks,
      ];
  List<String> get searchHistory => List.unmodifiable(_searchHistory);

  Future<void> init([SharedPreferences? prefs]) async {
    _prefs = prefs ?? await SharedPreferences.getInstance();

    final themeStr = _prefs?.getString(_keyThemeMode);
    _themeMode = themeStr == 'light' ? ThemeMode.light : ThemeMode.dark;

    _wifiOnly = _prefs?.getBool(_keyWifiOnly) ?? false;
    _maxConcurrentDownloads =
        (_prefs?.getInt(_keyMaxConcurrent) ?? 2).clamp(1, 4);
    _speedLimitKbps = _prefs?.getInt(_keySpeedLimitKbps) ?? 0;

    final bookmarksRaw = _prefs?.getString(_keyCustomBookmarks);
    if (bookmarksRaw != null && bookmarksRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(bookmarksRaw) as List<dynamic>;
        _customBookmarks = decoded
            .whereType<Map<String, dynamic>>()
            .map(SiteBookmark.fromJson)
            .toList();
      } catch (_) {
        _customBookmarks = [];
      }
    }

    _searchHistory = _prefs?.getStringList(_keySearchHistory) ?? [];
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

  Future<void> addCustomBookmark({
    required String title,
    required String url,
  }) async {
    var normalizedUrl = url.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }
    final cleanTitle =
        title.trim().isEmpty ? Uri.tryParse(normalizedUrl)?.host ?? 'Site' : title.trim();

    final exists = _customBookmarks.any(
      (b) => b.url.toLowerCase() == normalizedUrl.toLowerCase(),
    );
    if (exists) return;

    const palette = [
      0xFFFF3B30,
      0xFFFF9500,
      0xFF2563EB,
      0xFF10B981,
      0xFF8B5CF6,
      0xFFEC4899,
    ];
    final color = palette[_customBookmarks.length % palette.length];

    final bookmark = SiteBookmark(
      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      title: cleanTitle,
      url: normalizedUrl,
      iconName: 'public',
      colorHex: color,
      isBuiltIn: false,
    );
    _customBookmarks = [..._customBookmarks, bookmark];
    await _saveCustomBookmarks();
    notifyListeners();
  }

  Future<void> removeCustomBookmark(String id) async {
    _customBookmarks = _customBookmarks.where((b) => b.id != id).toList();
    await _saveCustomBookmarks();
    notifyListeners();
  }

  bool isUrlBookmarked(String url) {
    final normalized = url.trim().toLowerCase();
    return allBookmarks.any((b) => b.url.toLowerCase() == normalized);
  }

  Future<void> toggleBookmarkForUrl(String url, {String? title}) async {
    final normalized = url.trim().toLowerCase();
    final existingCustom = _customBookmarks
        .where((b) => b.url.toLowerCase() == normalized)
        .toList();
    if (existingCustom.isNotEmpty) {
      await removeCustomBookmark(existingCustom.first.id);
      return;
    }
    if (CuratedCatalog.builtInBookmarks
        .any((b) => b.url.toLowerCase() == normalized)) {
      return;
    }
    await addCustomBookmark(
      title: title ?? (Uri.tryParse(url)?.host ?? 'Saved Site'),
      url: url,
    );
  }

  Future<void> _saveCustomBookmarks() async {
    final jsonList = _customBookmarks.map((b) => b.toJson()).toList();
    await _prefs?.setString(_keyCustomBookmarks, jsonEncode(jsonList));
  }

  Future<void> addSearchQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final updated = [
      trimmed,
      ..._searchHistory.where((q) => q.toLowerCase() != trimmed.toLowerCase()),
    ];
    _searchHistory = updated.take(10).toList();
    await _prefs?.setStringList(_keySearchHistory, _searchHistory);
    notifyListeners();
  }

  Future<void> removeSearchQuery(String query) async {
    _searchHistory = _searchHistory.where((q) => q != query).toList();
    await _prefs?.setStringList(_keySearchHistory, _searchHistory);
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    _searchHistory = [];
    await _prefs?.remove(_keySearchHistory);
    notifyListeners();
  }
}
