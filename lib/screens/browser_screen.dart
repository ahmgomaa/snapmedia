import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../l10n/l10n.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../models/media_item.dart';
import '../services/download_manager_service.dart';
import '../services/extractor_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_picker_sheet.dart';
import '../widgets/text_isolation.dart';

class BrowserCoordinator extends ChangeNotifier {
  String _currentUrl = 'https://duckduckgo.com/';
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
  final ExtractorService _extractor = ExtractorService();
  WebViewController? _webController;

  int _lastHandledNonce = -1;
  int _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String _pageTitle = '';
  List<MediaFormatOption> _detectedFormats = [];

  /// The page's own title when it has one, otherwise the localized default.
  String _displayTitle(AppLocalizations l10n) =>
      _pageTitle.isEmpty ? l10n.openMediaBrowser : _pageTitle;

  /// Set while the page belongs to a site whose extractor has to read it, since
  /// those pages play through MSE and never expose an HTML5 source.
  ExtractorSite? _site;
  ExtractorResult? _siteResult;
  String? _siteError;
  bool _resolvingSite = false;
  String? _handledUrl;
  String? _sheetUrl;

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
            await _handlePage(url);
          },
        ),
      )
      ..loadRequest(Uri.parse(initialUrl));

    _webController = controller;
  }

  void _onUrlChanged(String url) {
    _urlController.text = url;
    context.read<BrowserCoordinator>().updateCurrentUrl(url);
    if (url == _handledUrl) return;
    // New page: drop the previous page's extractor state.
    final site = ExtractorSites.match(url);
    if (site == null && _site == null && _siteError == null) return;
    setState(() {
      _site = site;
      _siteResult = null;
      _siteError = null;
      _resolvingSite = false;
    });
  }

  /// Reads the page: the site extractor for the sites that need one, the HTML5
  /// scan for everything else.
  Future<void> _handlePage(String url) async {
    final site = ExtractorSites.match(url);
    if (site != null) {
      await _resolveWithExtractor(site, url);
      return;
    }
    await _scanCurrentPageForMedia();
  }

  Future<void> _resolveWithExtractor(ExtractorSite site, String url) async {
    if (_handledUrl == url && (_siteResult != null || _siteError != null)) {
      return;
    }
    _handledUrl = url;
    setState(() {
      _site = site;
      _siteResult = null;
      _siteError = null;
      _resolvingSite = true;
      _detectedFormats = [];
    });
    context.read<BrowserCoordinator>().updateDetectedCount(0);

    try {
      final result = await _extractor.resolve(url);
      if (!mounted) return;
      // The user may have navigated while this was in flight; a stale sheet would offer
      // formats that belong to the previous page.
      if (context.read<BrowserCoordinator>().currentUrl != url) {
        return;
      }
      setState(() {
        _siteResult = result;
        _resolvingSite = false;
      });
      context
          .read<BrowserCoordinator>()
          .updateDetectedCount(result.formats.length);
      if (_sheetUrl != url) {
        _sheetUrl = url;
        _showSiteFormatsSheet(site, url, result);
      }
    } on ExtractorException catch (error) {
      if (!mounted) return;
      if (error.code == 'NO_EXTRACTOR') {
        // Not a single-video page: leave the HTML5 scan in charge of it.
        setState(() {
          _resolvingSite = false;
          _site = null;
        });
        await _scanCurrentPageForMedia();
        return;
      }
      setState(() {
        _resolvingSite = false;
        _siteError = failureMessage(
          context.l10n,
          classifyExtractorFailure(error.code),
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _resolvingSite = false;
        _siteError = failureMessage(
          context.l10n,
          classifyDownloadFailure(error),
        );
      });
    }
  }

  void _retrySite() {
    final site = _site;
    if (site == null) return;
    final url = context.read<BrowserCoordinator>().currentUrl;
    _handledUrl = null;
    _sheetUrl = null;
    _resolveWithExtractor(site, url);
  }

  void _onScanPressed() {
    if (_site != null) {
      _retrySite();
      return;
    }
    _scanCurrentPageForMedia();
  }

  /// Turns what the extractor returned into the same sheet the Link tab uses.
  void _showSiteFormatsSheet(
    ExtractorSite site,
    String url,
    ExtractorResult result,
  ) {
    final item = result.toMediaItem(siteName: site.name, url: url);
    if (item == null) {
      setState(
        () => _siteError = context.l10n.noFormatsFrom(isolateLtr(site.name)),
      );
      return;
    }
    FormatPickerSheet.show(
      context,
      item: item,
      onDownloadStarted: widget.onDownloadQueued,
      onMuxedDownload: (video, audio) => _downloadPair(item, video, audio),
    );
  }

  /// A pick that has to be joined: the engine fetches the video stream and its
  /// audio stream and muxes them into one file with sound.
  Future<void> _downloadPair(
    MediaItem item,
    MediaFormatOption video,
    MediaFormatOption audio,
  ) {
    return context
        .read<DownloadManagerService>()
        .enqueueDownload(item: item, format: video, audio: audio);
  }

  void _onDownloadPressed() {
    final site = _site;
    if (site == null) {
      _openDetectedMediaSheet();
      return;
    }
    final result = _siteResult;
    if (result != null) {
      _showSiteFormatsSheet(
        site,
        context.read<BrowserCoordinator>().currentUrl,
        result,
      );
      return;
    }
    _retrySite();
  }

  Widget _buildSiteBanner(ThemeData theme) {
    final site = _site;
    if (site == null) return const SizedBox.shrink();

    if (_resolvingSite) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        child: Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.readingFormats(isolateLtr(site.name)),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    }

    final error = _siteError;
    if (error == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
      child: Card(
        elevation: 0,
        color: theme.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
          child: Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
              TextButton(
                onPressed: _retrySite,
                child: Text(context.l10n.retry),
              ),
            ],
          ),
        ),
      ),
    );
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

  Future<void> _scanCurrentPageForMedia() async {
    final ctrl = _webController;
    if (ctrl == null) return;
    final l10n = context.l10n;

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
        if (mediaUrl.isEmpty) {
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
                ? l10n.detectedAudio(isolateLtr(container.toUpperCase()))
                : l10n.detectedVideo(isolateLtr(container.toUpperCase())),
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
            label: l10n.extractAudioM4a,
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
          'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(trimmed)}';
    }

    _urlController.text = targetUrl;
    _onUrlChanged(targetUrl);
    _webController?.loadRequest(Uri.parse(targetUrl));
  }

  void _openDetectedMediaSheet() {
    if (_detectedFormats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.noDetectedMedia),
        ),
      );
      return;
    }

    final l10n = context.l10n;
    final currentUrl = context.read<BrowserCoordinator>().currentUrl;
    final host = Uri.tryParse(currentUrl)?.host ?? l10n.webFallback;
    final item = MediaItem(
      id: 'web_${currentUrl.hashCode}',
      title: _displayTitle(l10n),
      author: host,
      thumbnailUrl: '',
      sourceName: host,
      pageUrl: currentUrl,
      previewStreamUrl: _detectedFormats.first.url,
      formats: _detectedFormats,
    );

    FormatPickerSheet.show(
      context,
      item: item,
      onDownloadStarted: widget.onDownloadQueued,
      onMuxedDownload: (video, audio) => _downloadPair(item, video, audio),
    );
  }

  Widget _buildDownloadButton(ThemeData theme) {
    final l10n = context.l10n;
    final site = _site;
    if (site != null) {
      final result = _siteResult;
      final ready = result != null;
      return FloatingActionButton.extended(
        onPressed: _resolvingSite ? null : _onDownloadPressed,
        backgroundColor: ready
            ? AppTheme.primaryRed
            : theme.colorScheme.surfaceContainerHighest,
        foregroundColor:
            ready ? Colors.white : theme.textTheme.bodyLarge?.color,
        icon: _resolvingSite
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(ready ? Icons.arrow_downward_rounded : Icons.refresh_rounded),
        label: Text(
          _resolvingSite
              ? l10n.readingSite(isolateLtr(site.name))
              : ready
                  ? l10n.downloadCount(result.formats.length)
                  : l10n.retry,
        ),
      );
    }

    return FloatingActionButton.extended(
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
            ? l10n.downloadCount(_detectedFormats.length)
            : l10n.scanMedia,
      ),
    );
  }

  @override
  void dispose() {
    // The tab is unmounted when the user leaves it, so the WebView and its
    // Chromium instance go with it; the coordinator keeps the last URL so
    // coming back reopens the same page.
    _webController = null;
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coord = context.watch<BrowserCoordinator>();
    final theme = Theme.of(context);
    final l10n = context.l10n;

    if (coord.pendingUrl != null && coord.loadNonce != _lastHandledNonce) {
      _lastHandledNonce = coord.loadNonce;
      final urlToLoad = coord.pendingUrl!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        coord.clearPending();
        _navigateToInput(urlToLoad);
      });
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 8, 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l10n.backTooltip,
                    onPressed:
                        _canGoBack ? () => _webController?.goBack() : null,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: l10n.forwardTooltip,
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
                      // A typed address reads left-to-right even in Arabic.
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        hintText: l10n.urlHint,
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
                    tooltip: l10n.scanPageTooltip,
                    onPressed: _onScanPressed,
                    icon: const Icon(Icons.radar_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: l10n.reloadTooltip,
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
            if (_site != null && (_resolvingSite || _siteError != null))
              _buildSiteBanner(theme),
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
      floatingActionButton: _buildDownloadButton(theme),
    );
  }
}
