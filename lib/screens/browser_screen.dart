import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/media_item.dart';
import '../services/restricted_domain_policy.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_picker_sheet.dart';

class BrowserCoordinator extends ChangeNotifier {
  String _currentUrl = 'https://archive.org/details/movies';
  String? _pendingUrl;
  int _loadNonce = 0;
  int _detectedCount = 0;

  String get currentUrl => _currentUrl;
  String? get pendingUrl => _pendingUrl;
  int get loadNonce => _loadNonce;
  int get detectedCount => _detectedCount;

  void openUrl(String url) {
    var target = url.trim();
    if (target.isEmpty) return;
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      target = 'https://$target';
    }
    _pendingUrl = target;
    _currentUrl = target;
    _loadNonce++;
    notifyListeners();
  }

  void updateCurrentUrl(String url) {
    if (_currentUrl == url) return;
    _currentUrl = url;
    notifyListeners();
  }

  void updateDetectedCount(int count) {
    if (_detectedCount == count) return;
    _detectedCount = count;
    notifyListeners();
  }

  void clearPending() {
    _pendingUrl = null;
  }
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({
    super.key,
    required this.onDownloadQueued,
  });

  final VoidCallback onDownloadQueued;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _urlController = TextEditingController();
  WebViewController? _webController;

  int _lastHandledNonce = -1;
  int _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _isRestricted = false;
  String _pageTitle = 'Open Media Browser';
  List<MediaFormatOption> _detectedFormats = [];

  static const String _jsDetectorScript = r'''
    (function() {
      var found = [];
      var seen = {};
      function addUrl(url, kind) {
        if (!url || typeof url !== 'string') return;
        if (!/^https?:\/\//i.test(url)) return;
        if (seen[url]) return;
        seen[url] = true;
        found.push({ url: url, kind: kind });
      }
      var mediaEls = document.querySelectorAll('video, audio');
      for (var i = 0; i < mediaEls.length; i++) {
        var el = mediaEls[i];
        if (el.mediaKeys) continue;
        var kind = el.tagName.toLowerCase();
        if (el.currentSrc) addUrl(el.currentSrc, kind);
        if (el.src) addUrl(el.src, kind);
        var sources = el.querySelectorAll('source');
        for (var j = 0; j < sources.length; j++) {
          if (sources[j].src) addUrl(sources[j].src, kind);
        }
      }
      var links = document.querySelectorAll('a[href]');
      for (var k = 0; k < links.length; k++) {
        var href = links[k].href || '';
        if (/\.(mp4|webm|ogv|mp3|m4a|ogg|wav|flac)(\?.*)?$/i.test(href)) {
          var isAud = /\.(mp3|m4a|ogg|wav|flac)(\?.*)?$/i.test(href);
          addUrl(href, isAud ? 'audio' : 'video');
        }
      }
      return JSON.stringify(found.slice(0, 12));
    })();
  ''';

  @override
  void initState() {
    super.initState();
    final coord = context.read<BrowserCoordinator>();
    _urlController.text = coord.currentUrl;
    _isRestricted = RestrictedDomainPolicy.isRestrictedUrl(coord.currentUrl);
    _initWebViewIfSupported(coord.currentUrl);
  }

  void _initWebViewIfSupported(String initialUrl) {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (!mounted) return;
            setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (!mounted) return;
            _onUrlChanged(url);
          },
          onPageFinished: (url) async {
            if (!mounted) return;
            _onUrlChanged(url);
            await _refreshNavigationState();
            await _scanCurrentPageForMedia(url);
          },
        ),
      )
      ..loadRequest(Uri.parse(initialUrl));

    _webController = controller;
  }

  void _onUrlChanged(String url) {
    _urlController.text = url;
    final restricted = RestrictedDomainPolicy.isRestrictedUrl(url);
    context.read<BrowserCoordinator>().updateCurrentUrl(url);
    setState(() {
      _isRestricted = restricted;
      if (restricted) {
        _detectedFormats = [];
      }
    });
    if (restricted) {
      context.read<BrowserCoordinator>().updateDetectedCount(0);
    }
  }

  Future<void> _refreshNavigationState() async {
    final ctrl = _webController;
    if (ctrl == null) return;
    final back = await ctrl.canGoBack();
    final forward = await ctrl.canGoForward();
    final title = await ctrl.getTitle();
    if (!mounted) return;
    setState(() {
      _canGoBack = back;
      _canGoForward = forward;
      if (title != null && title.trim().isNotEmpty) {
        _pageTitle = title.trim();
      }
    });
  }

  Future<void> _scanCurrentPageForMedia(String url) async {
    if (RestrictedDomainPolicy.isRestrictedUrl(url)) {
      setState(() {
        _isRestricted = true;
        _detectedFormats = [];
      });
      context.read<BrowserCoordinator>().updateDetectedCount(0);
      return;
    }

    final ctrl = _webController;
    if (ctrl == null) return;

    try {
      final rawResult =
          await ctrl.runJavaScriptReturningResult(_jsDetectorScript);
      var jsonStr = rawResult.toString().trim();
      if (jsonStr.startsWith('"') && jsonStr.endsWith('"')) {
        jsonStr = jsonDecode(jsonStr) as String;
      }
      final list = jsonDecode(jsonStr) as List<dynamic>;

      final formats = <MediaFormatOption>[];
      String? firstMp4Url;

      for (var i = 0; i < list.length; i++) {
        final entry = list[i];
        if (entry is! Map<String, dynamic>) continue;
        final mediaUrl = entry['url']?.toString() ?? '';
        final kind = entry['kind']?.toString() ?? 'video';
        if (mediaUrl.isEmpty ||
            RestrictedDomainPolicy.isRestrictedUrl(mediaUrl)) {
          continue;
        }

        final uri = Uri.tryParse(mediaUrl);
        final ext = uri != null
            ? p.extension(uri.path).replaceFirst('.', '').toLowerCase()
            : '';
        final container = ext.isNotEmpty
            ? ext
            : (kind == 'audio' ? 'mp3' : 'mp4');
        final isAudio = kind == 'audio' ||
            ['mp3', 'm4a', 'ogg', 'wav', 'flac', 'aac'].contains(container);

        if (container == 'mp4' && firstMp4Url == null) {
          firstMp4Url = mediaUrl;
        }

        formats.add(
          MediaFormatOption(
            id: 'web_${i}_$container',
            label: isAudio
                ? 'Detected ${container.toUpperCase()} Audio'
                : 'Detected ${container.toUpperCase()} Video',
            container: container,
            isAudio: isAudio,
            requiresAudioExtraction: false,
            url: mediaUrl,
            qualityBadge: isAudio ? 'AUDIO' : 'WEB',
          ),
        );
      }

      if (firstMp4Url != null &&
          !formats.any((f) => f.requiresAudioExtraction)) {
        formats.insert(
          0,
          MediaFormatOption(
            id: 'web_extract_m4a',
            label: 'Extract Audio (M4A)',
            container: 'm4a',
            isAudio: true,
            requiresAudioExtraction: true,
            url: firstMp4Url,
            qualityBadge: 'M4A',
          ),
        );
      }

      if (!mounted) return;
      setState(() => _detectedFormats = formats);
      context.read<BrowserCoordinator>().updateDetectedCount(formats.length);
    } catch (_) {
      // Ignore JS scan errors on non-HTML pages.
    }
  }

  void _navigateToInput(String rawInput) {
    FocusScope.of(context).unfocus();
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    String targetUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      targetUrl = trimmed;
    } else if (trimmed.contains('.') && !trimmed.contains(' ')) {
      targetUrl = 'https://$trimmed';
    } else {
      targetUrl =
          'https://archive.org/search?query=${Uri.encodeQueryComponent(trimmed)}';
    }

    _urlController.text = targetUrl;
    _onUrlChanged(targetUrl);
    _webController?.loadRequest(Uri.parse(targetUrl));
  }

  void _showRestrictedBottomSheet() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.shield_outlined, color: AppTheme.accentGold),
                SizedBox(width: 10),
                Text(
                  'Download Policy Notice',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(RestrictedDomainPolicy.restrictionMessage),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('Internet Archive Movies'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _navigateToInput('https://archive.org/details/movies');
                  },
                ),
                ActionChip(
                  label: const Text('Wikimedia Commons'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _navigateToInput(
                        'https://commons.wikimedia.org/wiki/Category:Videos');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openDetectedMediaSheet() {
    if (_detectedFormats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No downloadable HTML5 video/audio detected yet. Start playing a video on the page or tap Scan.',
          ),
        ),
      );
      return;
    }

    final currentUrl = context.read<BrowserCoordinator>().currentUrl;
    final host = Uri.tryParse(currentUrl)?.host ?? 'Web';
    final item = MediaItem(
      id: 'web_${currentUrl.hashCode}',
      title: _pageTitle,
      author: host,
      thumbnailUrl: '',
      category: 'For You',
      sourceName: host,
      pageUrl: currentUrl,
      previewStreamUrl: _detectedFormats.first.url,
      formats: _detectedFormats,
    );

    FormatPickerSheet.show(
      context,
      item: item,
      onDownloadStarted: widget.onDownloadQueued,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coord = context.watch<BrowserCoordinator>();
    final settings = context.watch<SettingsService>();
    final theme = Theme.of(context);

    if (coord.pendingUrl != null && coord.loadNonce != _lastHandledNonce) {
      _lastHandledNonce = coord.loadNonce;
      final urlToLoad = coord.pendingUrl!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        coord.clearPending();
        _navigateToInput(urlToLoad);
      });
    }

    final isBookmarked = settings.isUrlBookmarked(coord.currentUrl);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed:
                        _canGoBack ? () => _webController?.goBack() : null,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Forward',
                    onPressed: _canGoForward
                        ? () => _webController?.goForward()
                        : null,
                    icon: const Icon(
                        Icons.arrow_forward_ios_rounded, size: 18),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _urlController,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      onSubmitted: _navigateToInput,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        hintText: 'Enter URL or search Archive.org',
                        filled: true,
                        fillColor: theme.cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Scan page for media',
                    onPressed: () =>
                        _scanCurrentPageForMedia(coord.currentUrl),
                    icon: const Icon(Icons.radar_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Bookmark site',
                    onPressed: () {
                      settings.toggleBookmarkForUrl(
                        coord.currentUrl,
                        title: _pageTitle,
                      );
                    },
                    icon: Icon(
                      isBookmarked
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: isBookmarked ? AppTheme.accentGold : null,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: () => _webController?.reload(),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
            ),
            if (_progress > 0 && _progress < 100)
              LinearProgressIndicator(
                value: _progress / 100.0,
                minHeight: 2.5,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppTheme.primaryRed),
              )
            else
              const Divider(height: 1),
            Expanded(
              child: _webController != null
                  ? WebViewWidget(controller: _webController!)
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.language_rounded, size: 48),
                            const SizedBox(height: 12),
                            Text(
                              coord.currentUrl,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: _isRestricted
          ? FloatingActionButton.extended(
              onPressed: _showRestrictedBottomSheet,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              foregroundColor: theme.textTheme.bodyLarge?.color,
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Restricted'),
            )
          : FloatingActionButton.extended(
              onPressed: _openDetectedMediaSheet,
              backgroundColor: _detectedFormats.isNotEmpty
                  ? AppTheme.primaryRed
                  : theme.colorScheme.surfaceContainerHighest,
              foregroundColor: _detectedFormats.isNotEmpty
                  ? Colors.white
                  : theme.textTheme.bodyLarge?.color,
              icon: const Icon(Icons.arrow_downward_rounded),
              label: Text(
                _detectedFormats.isNotEmpty
                    ? 'Download (${_detectedFormats.length})'
                    : 'Scan Media',
              ),
            ),
    );
  }
}
