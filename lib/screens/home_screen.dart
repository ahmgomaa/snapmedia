import 'package:flutter/services.dart' show Clipboard;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../l10n/failure_messages.dart';
import '../l10n/l10n.dart';
import '../models/failure_cause.dart';
import '../services/direct_url_inspector.dart';
import '../services/download_manager_service.dart';
import '../services/extractor_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/download_task_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/format_picker_sheet.dart';
import '../widgets/text_isolation.dart';
import '../widgets/section_header.dart';

bool _looksLikeHttpUrl(String input) {
  final trimmed = input.trim().toLowerCase();
  return trimmed.startsWith('http://') || trimmed.startsWith('https://');
}

/// Home: what this app does, in the order a person needs it. Paste a link,
/// watch what is downloading, and see which sites resolve themselves.
/// Everything below the paste field is real app state.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenUrlInBrowser,
    required this.onDownloadQueued,
    required this.onOpenDownloads,
    required this.onPlayTask,
  });

  final void Function(String url) onOpenUrlInBrowser;
  final VoidCallback onDownloadQueued;
  final VoidCallback onOpenDownloads;

  /// Plays a finished download, or previews it when it is a photo. The shell
  /// owns this: it is the same handler My Files uses.
  final void Function(DownloadTask task, List<DownloadTask> playlist) onPlayTask;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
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

  // ------------------------------------------------------------- intake

  Future<void> _pasteFromClipboard() async {
    String text = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = (data?.text ?? '').trim();
    } catch (_) {
      text = '';
    }
    if (!mounted) return;
    if (text.isEmpty) {
      _snack(context.l10n.pasteNothing);
      return;
    }
    if (!_looksLikeHttpUrl(text)) {
      _snack(context.l10n.pasteNotLink);
      return;
    }
    _urlController.text = text;
    await _inspectPastedUrl(text);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _submitUrl(String raw) async {
    final url = raw.trim();
    if (url.isEmpty) return;

    if (!_looksLikeHttpUrl(url)) {
      _snack(context.l10n.pasteHttpLink);
      return;
    }

    await _inspectPastedUrl(url);
  }

  Future<void> _inspectPastedUrl(String url) async {
    FocusScope.of(context).unfocus();
    setState(() => _inspectingUrl = true);
    try {
      final inspector = context.read<DirectUrlInspector>();
      final item = await inspector.inspectDirectUrl(url);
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
        builder: (ctx) {
          final l10n = ctx.l10n;
          return AlertDialog(
            title: Text(l10n.linkDidNotResolve),
            // A FormatException is the inspector saying the link is not a
            // direct media file, which is the app not recognising it; anything
            // else is a failure it cannot name.
            content: Text(
              failureMessage(
                l10n,
                e is FormatException
                    ? FailureCause.unknownLink
                    : FailureCause.unknown,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.close),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  widget.onOpenUrlInBrowser(url);
                },
                child: Text(l10n.openInAppBrowser),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _inspectingUrl = false);
      }
    }
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final downloads = context.watch<DownloadManagerService>();
    final activeTasks = downloads.activeQueueTasks;
    final completedTasks = downloads.completedTasks;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            _header(context, settings),
            _pasteField(context),
            _urlBanner(context),
            ..._downloadsSection(context, activeTasks, completedTasks),
            _extractorsSection(context),
            const SliverToBoxAdapter(child: SizedBox(height: AppTheme.space24)),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, SettingsService settings) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppTheme.gutter,
          AppTheme.space8,
          AppTheme.space8,
          AppTheme.space4,
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primaryRed, AppTheme.accentGold],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: const Icon(
                Icons.arrow_downward_rounded,
                color: Colors.white,
                size: 19,
              ),
            ),
            const SizedBox(width: AppTheme.space8),
            Expanded(
              child: Text(
                'SnapMedia',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            IconButton(
              tooltip: settings.isDarkMode
                  ? context.l10n.switchToLightMode
                  : context.l10n.switchToNightMode,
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
    );
  }

  /// The field rebuilds itself through a [ValueListenableBuilder] on the
  /// controller, so typing repaints the suffix buttons and the banner only,
  /// never the whole scroll view.
  Widget _pasteField(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppTheme.gutter,
          AppTheme.space8,
          AppTheme.gutter,
          AppTheme.space4,
        ),
        child: TextField(
          controller: _urlController,
          focusNode: _urlFocus,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          onSubmitted: _submitUrl,
          // A pasted address reads left to right even in Arabic.
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: context.l10n.urlFieldHint,
            prefixIcon: const Icon(Icons.link_rounded),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _urlController,
              builder: (context, value, _) {
                final typed = value.text.trim();
                if (typed.isEmpty) {
                  return IconButton(
                    tooltip: context.l10n.pasteFromClipboard,
                    onPressed: _pasteFromClipboard,
                    icon: const Icon(Icons.content_paste_rounded, size: 20),
                  );
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.clear,
                      onPressed: () => _urlController.clear(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                    IconButton(
                      tooltip: context.l10n.getThisFile,
                      onPressed: () => _submitUrl(typed),
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppTheme.primaryRed,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _urlBanner(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _urlController,
        builder: (context, value, _) {
          final typed = value.text.trim();
          if (!_looksLikeHttpUrl(typed)) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppTheme.gutter,
              AppTheme.space4,
              AppTheme.gutter,
              AppTheme.space4,
            ),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.space12),
                child: Row(
                  children: [
                    Icon(
                      _inspectingUrl
                          ? Icons.hourglass_top_rounded
                          : Icons.link_rounded,
                      color: AppTheme.primaryRed,
                    ),
                    const SizedBox(width: AppTheme.space12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.directLinkDetected,
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            // The pasted URL is Latin, so it is isolated from
                            // the right-to-left row around it.
                            isolateLtr(typed),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTheme.space8),
                    FilledButton(
                      onPressed: _inspectingUrl
                          ? null
                          : () => _inspectPastedUrl(typed),
                      child: Text(context.l10n.getFile),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _downloadsSection(
    BuildContext context,
    List<DownloadTask> activeTasks,
    List<DownloadTask> completedTasks,
  ) {
    if (activeTasks.isEmpty && completedTasks.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppTheme.space12),
            child: EmptyState(
              compact: true,
              icon: Icons.download_rounded,
              title: context.l10n.nothingDownloadingYet,
              message: context.l10n.nothingDownloadingBody,
              actionLabel: context.l10n.pasteLink,
              onAction: _pasteFromClipboard,
            ),
          ),
        ),
      ];
    }

    final manager = context.read<DownloadManagerService>();
    final anythingRunning = activeTasks.any(
      (t) => t.status == DownloadStatus.downloading,
    );

    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          title: anythingRunning
              ? context.l10n.downloadingTab(activeTasks.length)
              : context.l10n.downloadsCount(activeTasks.length),
          icon: Icons.downloading_rounded,
          actionLabel: context.l10n.seeAll,
          onAction: widget.onOpenDownloads,
        ),
      ),
      SliverToBoxAdapter(
        child: Column(
          children: [
            for (final task in activeTasks.take(3))
              DownloadTaskCard(
                task: task,
                onTogglePause: () {
                  if (task.status == DownloadStatus.downloading ||
                      task.status == DownloadStatus.queued ||
                      task.status == DownloadStatus.waitingForWifi) {
                    manager.pauseTask(task.id);
                  } else {
                    manager.resumeTask(task.id);
                  }
                },
                onCancel: () => manager.cancelAndDeleteTask(task.id),
              ),
          ],
        ),
      ),
      if (completedTasks.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            title: context.l10n.recentlySaved,
            icon: Icons.check_circle_rounded,
            actionLabel: context.l10n.seeAll,
            onAction: widget.onOpenDownloads,
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            children: [
              for (final task in completedTasks.take(2))
                DownloadTaskCard(
                  task: task,
                  onPlay: () => widget.onPlayTask(task, completedTasks),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _extractorsSection(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: context.l10n.sitesSnapmediaReads,
            subtitle: context.l10n.sitesSubtitle,
            icon: Icons.bolt_rounded,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.space12),
                child: Wrap(
                  spacing: AppTheme.space8,
                  runSpacing: AppTheme.space8,
                  children: [
                    for (final site in ExtractorSites.all)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.space12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusPill),
                          border: Border.all(color: theme.dividerColor),
                        ),
                        child: Text(
                          site.name,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
