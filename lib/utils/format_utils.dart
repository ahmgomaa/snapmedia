class FormatUtils {
  FormatUtils._();

  static String formatBytes(int? bytes) {
    if (bytes == null || bytes < 0) return 'Unknown size';
    if (bytes == 0) return '0 B';
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;

    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(2)} GB';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    }
    if (bytes >= kb) {
      return '${(bytes / kb).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  static String formatSpeed(int bytesPerSec) {
    if (bytesPerSec <= 0) return '0 KB/s';
    return '${formatBytes(bytesPerSec)}/s';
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

  static String formatCount(int? count) {
    if (count == null || count <= 0) return '';
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M views';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K views';
    }
    return '$count views';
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
