import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../l10n/l10n.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../services/download_manager_service.dart';
import '../services/extractor_service.dart';
import '../services/link_intake_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../utils/link_urls.dart';
import '../widgets/text_isolation.dart';

/// Paste a link, pick a real format the site reports, download it.
class LinkScreen extends StatefulWidget {
  const LinkScreen({super.key, this.onOpenDownloads});

  final VoidCallback? onOpenDownloads;

  @override
  State<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends State<LinkScreen> {
  final TextEditingController _controller = TextEditingController();
  final ExtractorService _extractor = ExtractorService();

  LinkIntakeService? _intake;

  ExtractorResult? _result;
  String? _error;
  String? _log;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final intake = context.read<LinkIntakeService>();
    if (identical(intake, _intake)) return;
    _intake?.removeListener(_onIntake);
    _intake = intake..addListener(_onIntake);
    // A link may already be waiting: the shell switched to this tab for it, or
    // the app was launched with it before this screen existed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onIntake();
    });
  }

  @override
  void dispose() {
    _intake?.removeListener(_onIntake);
    _controller.dispose();
    super.dispose();
  }

  /// Resolves a link that arrived from the deep-link channel or the clipboard.
  void _onIntake() {
    final request = _intake?.take();
    if (request == null || !mounted) return;
    _controller.text = request.url;
    _resolve();
  }

  void _showMessage(String message) {
    setState(() {
      _busy = false;
      _result = null;
      _log = null;
      _error = message;
    });
  }

  Future<void> _resolve() async {
    if (_controller.text.trim().isEmpty) {
      _showMessage(context.l10n.pasteLinkFirst);
      return;
    }
    final link = LinkUrls.webLink(_controller.text);
    if (link.isEmpty) {
      _showMessage(
        'That is not a link. Paste a URL that starts with http:// or https://.',
      );
      return;
    }
    if (_controller.text.trim() != link) {
      _controller.text = link;
    }
    if (!LinkUrls.isSupported(link)) {
      // Said here rather than after a native round trip, so an unsupported
      // link reads as a plain sentence instead of a failure from the extractor.
      _showMessage(
        'SnapMedia reads YouTube, TikTok, X and Facebook links here. For a '
        'direct media file, paste it on Home.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _log = null;
    });
    try {
      final result = await _extractor.resolve(link);
      if (!mounted) return;
      setState(() {
        _result = result;
        _log = result.logLine;
        _busy = false;
      });
    } on ExtractorException catch (error) {
      if (!mounted) return;
      _showMessage(
        failureMessage(
          context.l10n,
          classifyExtractorFailure(error.code),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        failureMessage(
          context.l10n,
          classifyDownloadFailure(error),
        ),
      );
    }
  }

  Future<void> _download(ExtractorFormat format) async {
    final result = _result;
    if (result == null) return;
    final l10n = context.l10n;
    final manager = context.read<DownloadManagerService>();
    final title =
        result.title.isEmpty ? l10n.snapmediaDownload : result.title;
    try {
      await manager.enqueueDirect(
        title: title,
        url: format.url,
        container: format.container,
        isAudio: format.isAudio,
        isImage: format.isImage,
        sizeBytes: format.sizeBytes,
        sourceName: result.site.isEmpty ? l10n.siteFallback : result.site,
        headers: format.headers,
        thumbnailUrl: result.thumbnailUrl,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.couldNotStartDownload(isolateLtr(error.toString())),
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    final openDownloads = widget.onOpenDownloads;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.downloadingFormat(isolateLtr(format.label))),
        action: openDownloads == null
            ? null
            : SnackBarAction(
                label: l10n.myFilesTitle,
                textColor: AppTheme.accentGold,
                onPressed: openDownloads,
              ),
      ),
    );
  }

  String _resultMeta(ExtractorResult result) {
    return [
      if (result.author.isNotEmpty) result.author,
      if (result.durationSeconds > 0)
        FormatUtils.formatDuration(result.durationSeconds),
    ].join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final resultMeta = _result == null ? '' : _resultMeta(_result!);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.linkTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.linkIntro,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _resolve(),
            // A pasted link is Latin, so the field itself reads left-to-right.
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              hintText: 'https://',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.search_rounded),
                onPressed: _busy ? null : _resolve,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
          if (_result != null) ...[
            const SizedBox(height: 8),
            Text(
              _result!.title.isEmpty ? l10n.thatLink : _result!.title,
              style: theme.textTheme.titleMedium,
            ),
            if (resultMeta.isNotEmpty)
              Text(
                resultMeta,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (_log != null && _log!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _log!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            ..._result!.formats.map(
              (format) => Card(
                child: ListTile(
                  leading: Icon(
                    format.isAudio
                        ? Icons.audiotrack_rounded
                        : Icons.movie_rounded,
                  ),
                  title: Text(format.label),
                  subtitle: Text(
                    format.sizeBytes > 0
                        ? FormatUtils.formatBytes(format.sizeBytes,
                            approximate: format.sizeApproximate)
                        : format.container.toUpperCase(),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.download_rounded),
                    onPressed: () => _download(format),
                  ),
                  onTap: () => _download(format),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
