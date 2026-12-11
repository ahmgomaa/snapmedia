import 'package:flutter/services.dart' show Clipboard;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/link_urls.dart';

/// Reads the clipboard as plain text. Swapped out in tests.
typedef ClipboardTextReader = Future<String?> Function();

/// Loads the preferences store. Swapped out in tests.
typedef PrefsLoader = Future<SharedPreferences> Function();

Future<String?> _readClipboard() async {
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  } catch (_) {
    // No clipboard on this platform, or the read was refused.
    return null;
  }
}

/// The "Paste link?" offer.
///
/// Android only lets an app read the clipboard while it is in the foreground,
/// so the shell asks on start-up and on every return to the foreground. A link
/// that has been offered is remembered, so the same link is never offered
/// twice, not even after a restart.
class ClipboardLinkOffer extends ChangeNotifier {
  ClipboardLinkOffer({SharedPreferences? prefs, ClipboardTextReader? read})
      : _loadPrefs =
            prefs == null ? SharedPreferences.getInstance : (() async => prefs),
        _read = read ?? _readClipboard;

  static const String prefsKey = 'snapmedia_clipboard_offered_links';

  /// How many offered links are remembered. Older ones are forgotten so the
  /// list cannot grow without bound; 20 is far more than a user copies in a
  /// session, and a link that falls off can be offered again.
  static const int _remembered = 20;

  final PrefsLoader _loadPrefs;
  final ClipboardTextReader _read;

  String? _url;
  bool _checking = false;

  /// The link being offered, or null when no banner is showing.
  String? get url => _url;
  bool get hasOffer => _url != null;

  /// Reads the clipboard and offers a supported link that has not been offered
  /// before. Safe to call on every resume: it does nothing when a banner is
  /// already up or the clipboard holds nothing new.
  Future<void> check() async {
    if (_checking || _url != null) return;
    _checking = true;
    try {
      final url = LinkUrls.firstSupportedLink(await _read());
      if (url == null) return;
      final prefs = await _loadPrefs();
      final offered = prefs.getStringList(prefsKey) ?? const <String>[];
      if (offered.contains(url)) return;
      final kept = <String>[...offered, url];
      while (kept.length > _remembered) {
        kept.removeAt(0);
      }
      await prefs.setStringList(prefsKey, kept);
      _url = url;
      notifyListeners();
    } finally {
      _checking = false;
    }
  }

  /// Hides the banner and hands the link back, or null when there is none.
  String? take() {
    final url = _url;
    if (url == null) return null;
    _url = null;
    notifyListeners();
    return url;
  }

  /// Hides the banner without using the link.
  void dismiss() {
    if (_url == null) return;
    _url = null;
    notifyListeners();
  }
}
