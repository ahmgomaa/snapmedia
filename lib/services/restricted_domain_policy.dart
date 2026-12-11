class RestrictedUrlException implements Exception {
  const RestrictedUrlException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RestrictedDomainPolicy {
  RestrictedDomainPolicy._();

  static const List<String> _restrictedDomains = [
    'youtube.com',
    'youtu.be',
    'googlevideo.com',
    'netflix.com',
    'spotify.com',
    'disneyplus.com',
    'hulu.com',
    'primevideo.com',
    'tiktok.com',
    'instagram.com',
    'facebook.com',
    'fb.watch',
    'twitch.tv',
    'soundcloud.com',
    'deezer.com',
    'apple.com',
  ];

  static const List<String> supportedExtensions = [
    '.mp4',
    '.webm',
    '.ogv',
    '.mp3',
    '.m4a',
    '.aac',
    '.ogg',
    '.wav',
    '.flac',
  ];

  static const String restrictionMessage =
      'Downloads from DRM-protected or download-restricted platforms (such as YouTube, Netflix, Spotify, TikTok, Instagram, Facebook, and Twitch) are not supported. SnapMedia supports open Creative Commons catalogs (Internet Archive, Wikimedia Commons), public-domain feeds, and direct non-DRM HTML5 media URLs.';

  static bool isRestrictedUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;

    final uri = Uri.tryParse(trimmed) ?? Uri.tryParse('https://$trimmed');
    if (uri == null) return false;

    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;

    for (final domain in _restrictedDomains) {
      if (host == domain || host.endsWith('.$domain')) {
        return true;
      }
    }
    return false;
  }

  static bool isDirectMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    if (isRestrictedUrl(trimmed)) return false;

    final pathLower = uri.path.toLowerCase();
    for (final ext in supportedExtensions) {
      if (pathLower.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }

  static bool looksLikeHttpUrl(String input) {
    final trimmed = input.trim().toLowerCase();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }
}
