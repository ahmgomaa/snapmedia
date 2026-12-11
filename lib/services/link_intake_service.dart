import 'package:material_ui/material_ui.dart';

import '../utils/link_urls.dart';

/// Where a link came from.
enum LinkSource {
  /// Another app or the browser opened a supported link with SnapMedia.
  deepLink,

  /// The clipboard offer the shell shows when the clipboard holds a link.
  clipboard,
}

/// One link waiting for the Link tab to resolve it.
class LinkRequest {
  const LinkRequest({required this.url, required this.source});

  final String url;
  final LinkSource source;

  @override
  String toString() => 'LinkRequest($url from ${source.name})';
}

/// The one way a link gets into the Flutter UI from outside the app.
///
/// The deep-link channel and the clipboard offer both push here. The shell
/// listens to switch to the Link tab, and the tab listens to resolve the link,
/// so neither has to know about the other.
class LinkIntakeService extends ChangeNotifier {
  LinkRequest? _pending;

  /// The link waiting to be resolved, if any.
  LinkRequest? get pending => _pending;

  /// Queues [url] for the Link tab. Text that holds no web link is ignored.
  void submit(String url, {required LinkSource source}) {
    final link = LinkUrls.webLink(url);
    if (link.isEmpty) return;
    _pending = LinkRequest(url: link, source: source);
    notifyListeners();
  }

  /// Takes the pending link, so one arrival is resolved once.
  LinkRequest? take() {
    final request = _pending;
    _pending = null;
    return request;
  }
}
