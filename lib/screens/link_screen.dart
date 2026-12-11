import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../l10n/l10n.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../services/download_manager_service.dart';
import '../services/extractor_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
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

  ExtractorResult? _result;
  String? _error;
  String? _log;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    final link = _controller.text.trim();
    if (link.isEmpty) {
      setState(() => _error = context.l10n.pasteLinkFirst);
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
      setState(() {
        _error = failureMessage(
          context.l10n,
          classifyExtractorFailure(error.code),
        );
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = failureMessage(
          context.l10n,
          classifyDownloadFailure(error),
        );
        _busy = false;
      });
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
                        ? FormatUtils.formatBytes(format.sizeBytes)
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
