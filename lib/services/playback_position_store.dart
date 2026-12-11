import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Remembers where playback stopped for each file, so opening the same file
/// again picks up there instead of at the beginning.
///
/// Positions are keyed per file: a downloaded file is keyed by its path, a
/// stream by the media id. Only positions that are worth resuming are kept.
class PlaybackPositionStore {
  PlaybackPositionStore({SharedPreferences? prefs}) {
    _prefs = prefs;
  }

  static const String storageKey = 'snapmedia_resume_positions';

  /// A stop this close to the start is the start, not a resume point.
  static const Duration minResume = Duration(seconds: 5);

  /// Stopping this close to the end counts as having finished the file.
  static const Duration endTolerance = Duration(seconds: 5);

  /// Old entries are dropped once the store grows past this.
  static const int maxEntries = 300;

  SharedPreferences? _prefs;
  Future<void>? _loading;
  final Map<String, int> _positions = <String, int>{};

  static String keyForLocalFile(String path) => 'file:$path';

  static String keyForStream(String mediaId) => 'stream:$mediaId';

  /// Reads the saved positions once. Safe to call from anywhere.
  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    _positions.clear();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((key, value) {
          if (value is num && value > 0) {
            _positions['$key'] = value.toInt();
          }
        });
      }
    } catch (_) {
      _positions.clear();
    }
  }

  /// The saved position for [key], or null when there is nothing to resume.
  Duration? positionFor(String key) {
    final ms = _positions[key];
    if (ms == null || ms <= 0) return null;
    return Duration(milliseconds: ms);
  }

  /// Saves [position] for [key]. A position at the very start or within
  /// [endTolerance] of [duration] forgets the entry instead, so a finished file
  /// starts over next time.
  Future<void> save(
    String key, {
    required Duration position,
    required Duration duration,
  }) async {
    await ensureLoaded();
    final ms = position.inMilliseconds;
    final total = duration.inMilliseconds;
    final reachedEnd =
        total > 0 && (total - ms) <= endTolerance.inMilliseconds;

    if (ms < minResume.inMilliseconds || reachedEnd) {
      if (_positions.remove(key) == null) return;
    } else {
      // Re-insert so the most recently played file is the last to be dropped.
      _positions.remove(key);
      _positions[key] = ms;
    }
    await _persist();
  }

  /// Forgets [key], e.g. because the file was deleted.
  Future<void> clear(String key) async {
    await ensureLoaded();
    if (_positions.remove(key) != null) {
      await _persist();
    }
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) return;
    while (_positions.length > maxEntries) {
      _positions.remove(_positions.keys.first);
    }
    await prefs.setString(storageKey, jsonEncode(_positions));
  }
}
