class FormatUtils {
  FormatUtils._();

  /// [unknown] is the localized label for a size the app does not know yet;
  /// the units stay in Latin script on purpose, since MB and GB read that way
  /// in Arabic too.
  static String formatBytes(
    int? bytes, {
    String unknown = 'Unknown size',
    bool approximate = false,
  }) {
    if (bytes == null || bytes < 0) return unknown;
    if (bytes == 0) return '0 B';
    // A size the site did not state is marked, so nobody plans around a guess.
    final mark = approximate ? '~' : '';
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;

    if (bytes >= gb) {
      return '$mark${(bytes / gb).toStringAsFixed(2)} GB';
    }
    if (bytes >= mb) {
      return '$mark${(bytes / mb).toStringAsFixed(1)} MB';
    }
    if (bytes >= kb) {
      return '$mark${(bytes / kb).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  static String formatSpeed(
    int bytesPerSec, {
    String unknown = 'Unknown size',
  }) {
    if (bytesPerSec <= 0) return '0 KB/s';
    return '${formatBytes(bytesPerSec, unknown: unknown)}/s';
  }

  static String formatDuration(int? totalSeconds) {
    if (totalSeconds == null || totalSeconds <= 0) return '';
    final duration = Duration(seconds: totalSeconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  static String formatDurationFromDuration(Duration d) {
    final total = d.inSeconds;
    if (total <= 0) return '00:00';
    return formatDuration(total);
  }

  static String sanitizeFileName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'snapmedia_file';
    return cleaned.length > 72 ? cleaned.substring(0, 72).trim() : cleaned;
  }
}
