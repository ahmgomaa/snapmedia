import '../services/extractor_service.dart';

/// Finding and checking the links SnapMedia can open.
///
/// One place for "is this a web link", "which link is in this text" and "do we
/// have an extractor for it", so the paste field, the clipboard offer and the
/// deep-link path all agree on what counts as a link.
class LinkUrls {
  LinkUrls._();

  /// A web link inside free text: up to the next space, quote or bracket.
  static final RegExp _http =
      RegExp(r'''https?://[^\s<>"'`]+''', caseSensitive: false);

  /// Every http(s) link in [text], trailing sentence punctuation trimmed.
  static List<String> httpUrls(String? text) {
    if (text == null || text.isEmpty) return const <String>[];
    final found = <String>[];
    for (final match in _http.allMatches(text)) {
      final url = _trimTrailing(match.group(0) ?? '');
      if (url.isNotEmpty) found.add(url);
    }
    return found;
  }

  /// The first http(s) link in [text], or null.
  static String? firstHttpUrl(String? text) {
    final found = httpUrls(text);
    return found.isEmpty ? null : found.first;
  }

  /// The first link in [text] that a site extractor answers for, or null.
  static String? firstSupportedLink(String? text) {
    for (final url in httpUrls(text)) {
      if (isSupported(url)) return url;
    }
    return null;
  }

  /// The link to hand to the extractor, or '' when [text] holds no web link.
  ///
  /// A host typed without a scheme ("youtu.be/abc") is read as https, because
  /// that is what the user meant; anything else that is not an http(s) link is
  /// refused rather than guessed at.
  static String webLink(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final found = firstHttpUrl(trimmed);
    if (found != null) return found;
    if (trimmed.contains(RegExp(r'\s')) || !trimmed.contains('.')) return '';
    final candidate = Uri.tryParse('https://$trimmed');
    if (candidate == null) return '';
    // A host, not a version number: the last label has to be letters.
    if (!RegExp(r'^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$')
        .hasMatch(candidate.host)) {
      return '';
    }
    return 'https://$trimmed';
  }

  /// Whether the app has an extractor for [url]'s site.
  static bool isSupported(String url) => ExtractorSites.match(url) != null;

  static String _trimTrailing(String url) {
    var end = url.length;
    while (end > 0) {
      final last = url[end - 1];
      final drop = last == '.' ||
          last == ',' ||
          last == ';' ||
          last == ':' ||
          last == '!' ||
          last == '?' ||
          last == ')' ||
          last == ']' ||
          last == '}' ||
          last == '>' ||
          last == '"' ||
          last == "'";
      if (!drop) break;
      end--;
    }
    return url.substring(0, end);
  }
}
