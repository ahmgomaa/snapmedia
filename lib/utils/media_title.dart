/// The one line a person reads to know what they are about to download.
///
/// A site's own title is not a title: on X it is the post itself, which can run
/// to a paragraph and carry a `t.co` link; on TikTok it is the caption. Set that
/// in a picker row and the row reads as page content with a URL in it. This
/// turns it into something scannable - the author, then the first words of the
/// post - and falls back to a plain description when there is nothing usable.
library;

/// Marks that carry no meaning in a title and wreck the layout: zero-width
/// joiners and the bidi isolates a site may have wrapped its text in.
final RegExp _invisible = RegExp('[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');

/// Anything that reads as a link: a full URL, a bare `www.` host, or a short
/// link service such as `t.co/abc123`.
final RegExp _links = RegExp(
  r'(https?://\S+|www\.\S+|\b(?:t\.co|bit\.ly|buff\.ly|dlvr\.it|fb\.watch)/\S+)',
  caseSensitive: false,
);

/// Hashtag and mention runs are fine in a post, noise in a row label.
final RegExp _spaces = RegExp(r'\s+');

/// The longest title a picker row will carry before it is cut at a word.
const int kMediaTitleMaxChars = 64;

/// A short, clean title for [rawTitle], the way a picker row should show it.
///
/// [author] is the handle or channel the site reported. [site] names the site
/// for the fallback, e.g. `X` becomes "Video from X".
String mediaDisplayTitle({
  required String site,
  required String author,
  required String rawTitle,
  int maxChars = kMediaTitleMaxChars,
}) {
  final handle = _cleanAuthor(author, site);
  final text = _cleanText(rawTitle, maxChars);

  if (text.isEmpty) {
    return handle.isEmpty ? 'Video from ${_siteName(site)}' : handle;
  }
  if (handle.isEmpty) return text;
  return '$handle · $text';
}

String _siteName(String site) {
  final trimmed = site.trim();
  return trimmed.isEmpty ? 'this site' : trimmed;
}

/// `@handle` for a bare handle, the handle as given when it already carries the
/// marker, and nothing when the site reported no author (or reported the site
/// name again, which is not an author).
String _cleanAuthor(String author, String site) {
  final trimmed = author.replaceAll(_invisible, '').trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.toLowerCase() == site.trim().toLowerCase()) return '';
  if (trimmed.contains(' ')) return _truncate(trimmed, 32);
  return trimmed.startsWith('@') ? trimmed : '@$trimmed';
}

String _cleanText(String rawTitle, int maxChars) {
  var text = rawTitle
      .replaceAll(_invisible, '')
      .replaceAll(_links, ' ')
      .replaceAll(_spaces, ' ')
      .trim();
  // A title that was nothing but a link leaves punctuation behind.
  text = text.replaceAll(RegExp(r'^[\s\-–—·|:.,]+|[\s\-–—·|:.,]+$'), '');
  return _truncate(text, maxChars);
}

/// Cuts at a word boundary so a row never ends mid-word, and marks the cut.
String _truncate(String text, int maxChars) {
  if (text.length <= maxChars) return text;
  final cut = text.substring(0, maxChars);
  final space = cut.lastIndexOf(' ');
  final head = space > maxChars ~/ 2 ? cut.substring(0, space) : cut;
  return '${head.trimRight()}…';
}
