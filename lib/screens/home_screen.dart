import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/open_media_api_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_picker_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenUrlInBrowser,
    required this.onDownloadQueued,
  });

  final void Function(String url) onOpenUrlInBrowser;
  final VoidCallback onDownloadQueued;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

bool _looksLikeHttpUrl(String input) {
  final trimmed = input.trim().toLowerCase();
  return trimmed.startsWith('http://') || trimmed.startsWith('https://');
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocus = FocusNode();

  bool _inspectingUrl = false;

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  Future<void> _submitUrl(String raw) async {
    final url = raw.trim();
    if (url.isEmpty) return;

    if (!_looksLikeHttpUrl(url)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Paste a link that starts with http:// or https://',
          ),
        ),
      );
      return;
    }

    await _inspectPastedUrl(url);
  }

  Future<void> _inspectPastedUrl(String url) async {
    FocusScope.of(context).unfocus();
    setState(() => _inspectingUrl = true);
    try {
      final api = context.read<OpenMediaApiService>();
      final item = await api.inspectDirectUrl(url);
      if (!mounted) return;
      await FormatPickerSheet.show(
        context,
        item: item,
        onDownloadStarted: widget.onDownloadQueued,
      );
    } catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Direct URL Notice'),
          content: Text(e.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.onOpenUrlInBrowser(url);
              },
              child: const Text('Open in Browser'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _inspectingUrl = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsService>();

    final typedText = _urlController.text.trim();
    final showDirectUrlBanner = _looksLikeHttpUrl(typedText);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryRed, AppTheme.accentGold],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.arrow_downward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'SnapMedia',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: settings.isDarkMode
                          ? 'Switch to Standard Light Mode'
                          : 'Switch to Night Mode',
                      onPressed: settings.toggleThemeMode,
                      icon: Icon(
                        settings.isDarkMode
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _urlController,
                  focusNode: _urlFocus,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _submitUrl,
                  decoration: InputDecoration(
                    hintText: 'Paste a direct video or audio URL',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_urlController.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear',
                            onPressed: () {
                              setState(() => _urlController.clear());
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        IconButton(
                          tooltip: 'Download',
                          onPressed: () => _submitUrl(_urlController.text),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            color: AppTheme.primaryRed,
                          ),
                        ),
                      ],
                    ),
                    filled: true,
                    fillColor: theme.cardColor,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.16),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (showDirectUrlBanner)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Card(
                    color: AppTheme.primaryRed.withValues(alpha: 0.12),
                    elevation: 0,
                    child: ListTile(
                      leading: _inspectingUrl
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.link_rounded,
                              color: AppTheme.primaryRed),
                      title: const Text(
                        'Inspect & Download Direct URL',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        typedText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.download_rounded,
                          color: AppTheme.primaryRed),
                      onTap: _inspectingUrl
                          ? null
                          : () => _inspectPastedUrl(typedText),
                    ),
                  ),
                ),
              ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Paste a link to a direct video or audio file to pick a format and download it, or open any page in the Browser tab and download what it finds.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodyMedium?.color
                          ?.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
