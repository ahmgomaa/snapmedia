import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/media_item.dart';
import '../models/site_bookmark.dart';
import '../services/curated_catalog.dart';
import '../services/open_media_api_service.dart';
import '../services/restricted_domain_policy.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_picker_sheet.dart';
import '../widgets/media_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenUrlInBrowser,
    required this.onPlayItem,
    required this.onDownloadQueued,
  });

  final void Function(String url) onOpenUrlInBrowser;
  final void Function(MediaItem item, List<MediaItem> playlist) onPlayItem;
  final VoidCallback onDownloadQueued;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _selectedCategory = CuratedCatalog.categories.first;
  bool _showSites = true;
  bool _isSearching = false;
  bool _inspectingUrl = false;
  String _activeQuery = '';
  List<MediaItem>? _searchResults;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _submitSearch(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _activeQuery = '';
        _searchResults = null;
        _isSearching = false;
      });
      return;
    }

    if (RestrictedDomainPolicy.looksLikeHttpUrl(query)) {
      await _inspectPastedUrl(query);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _activeQuery = query;
      _isSearching = true;
    });

    await context.read<SettingsService>().addSearchQuery(query);
    if (!mounted) return;
    final api = context.read<OpenMediaApiService>();
    final items = await api.search(query);
    if (!mounted) return;
    setState(() {
      _searchResults = items;
      _isSearching = false;
    });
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
    } on RestrictedUrlException catch (e) {
      if (!mounted) return;
      await _showInfoDialog('Unsupported Platform', e.message);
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

  Future<void> _showInfoDialog(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddSiteDialog() async {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final settings = context.read<SettingsService>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Website Bookmark'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Site name',
                hintText: 'e.g. NASA Videos',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Website URL',
                hintText: 'https://archive.org/details/movies',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (urlCtrl.text.trim().isEmpty) return;
              await settings.addCustomBookmark(
                title: titleCtrl.text,
                url: urlCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    urlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsService>();
    final displayItems = _searchResults ??
        CuratedCatalog.filterByCategory(_selectedCategory);

    final typedText = _searchController.text.trim();
    final showDirectUrlBanner = RestrictedDomainPolicy.looksLikeHttpUrl(typedText);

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
                  controller: _searchController,
                  focusNode: _searchFocus,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _submitSearch,
                  decoration: InputDecoration(
                    hintText: 'Search videos, music, or paste direct media URL',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_searchController.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear',
                            onPressed: () {
                              _searchController.clear();
                              _submitSearch('');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        IconButton(
                          tooltip: 'Go',
                          onPressed: () =>
                              _submitSearch(_searchController.text),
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
            if (settings.searchHistory.isNotEmpty && _activeQuery.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: settings.searchHistory.map((q) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: const Icon(Icons.history_rounded, size: 15),
                          label: Text(q),
                          onPressed: () {
                            _searchController.text = q;
                            _submitSearch(q);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
                child: Row(
                  children: [
                    Text(
                      'Open Media Sites',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _showSites = !_showSites),
                      icon: Icon(
                        _showSites
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                      ),
                      label: Text(_showSites ? 'Hide' : 'Show'),
                    ),
                  ],
                ),
              ),
            ),
            if (_showSites)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 8,
                    children: [
                      ...settings.allBookmarks.map(
                        (b) => _BookmarkTile(
                          bookmark: b,
                          onTap: () => widget.onOpenUrlInBrowser(b.url),
                          onLongPress: b.isBuiltIn
                              ? null
                              : () async {
                                  await settings.removeCustomBookmark(b.id);
                                },
                        ),
                      ),
                      _AddSiteTile(onTap: _showAddSiteDialog),
                    ],
                  ),
                ),
              ),
            if (_searchResults != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Results for "$_activeQuery" (${displayItems.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          _searchController.clear();
                          _submitSearch('');
                        },
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: CuratedCatalog.categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = CuratedCatalog.categories[index];
                      final selected = cat == _selectedCategory;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: selected,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? Colors.white
                              : theme.textTheme.bodyMedium?.color,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      );
                    },
                  ),
                ),
              ),
            if (_isSearching)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
              )
            else if (displayItems.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No matching open media found. Try another keyword or open a portal in the Browser tab.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: displayItems.length,
                itemBuilder: (context, index) {
                  final item = displayItems[index];
                  return MediaCard(
                    item: item,
                    onTapPlay: () => _handlePlayItem(item, displayItems),
                    onTapDownload: () {
                      FormatPickerSheet.show(
                        context,
                        item: item,
                        onDownloadStarted: widget.onDownloadQueued,
                      );
                    },
                  );
                },
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  Future<void> _handlePlayItem(MediaItem item, List<MediaItem> list) async {
    var playable = item;
    if (playable.previewStreamUrl == null && playable.formats.isEmpty) {
      playable = await context.read<OpenMediaApiService>().resolveFormats(item);
      if (!mounted) return;
    }
    if (playable.previewStreamUrl == null && playable.formats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No playable stream available for this item.'),
        ),
      );
      return;
    }
    widget.onPlayItem(playable, list);
  }
}

class _BookmarkTile extends StatelessWidget {
  const _BookmarkTile({
    required this.bookmark,
    required this.onTap,
    this.onLongPress,
  });

  final SiteBookmark bookmark;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  IconData _resolveIcon(String name) {
    switch (name) {
      case 'movie':
        return Icons.movie_rounded;
      case 'music_note':
        return Icons.music_note_rounded;
      case 'video_library':
        return Icons.video_library_rounded;
      case 'rocket_launch':
        return Icons.rocket_launch_rounded;
      case 'animation':
        return Icons.animation_rounded;
      case 'theaters':
        return Icons.theaters_rounded;
      default:
        return Icons.public_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.of(context).size.width - 40) / 4;
    final tileColor = Color(bookmark.colorHex);
    return SizedBox(
      width: width.clamp(70.0, 96.0),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tileColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(_resolveIcon(bookmark.iconName), color: tileColor),
              ),
              const SizedBox(height: 6),
              Text(
                bookmark.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddSiteTile extends StatelessWidget {
  const _AddSiteTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.of(context).size.width - 40) / 4;
    final theme = Theme.of(context);
    return SizedBox(
      width: width.clamp(70.0, 96.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.dividerColor.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(Icons.add_rounded),
              ),
              const SizedBox(height: 6),
              const Text(
                'Add Site',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
