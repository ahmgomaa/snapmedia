import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../services/clipboard_link_offer.dart';
import '../services/deep_link_service.dart';
import '../l10n/l10n.dart';
import '../services/download_manager_service.dart';
import '../services/link_intake_service.dart';
import '../services/player_controller_service.dart';
import '../services/saved_file_service.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/clipboard_link_banner.dart';
import '../widgets/mini_player_bar.dart';
import 'browser_screen.dart';
import 'downloads_screen.dart';
import 'full_player_screen.dart';
import 'home_screen.dart';
import 'link_screen.dart';
import 'settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  static const int _linkTabIndex = 1;
  static const int _browserTabIndex = 2;
  static const int _settingsTabIndex = 4;

  int _selectedIndex = 0;
  int _downloadsTabNonce = 0;

  LinkIntakeService? _intake;
  ClipboardLinkOffer? _offer;
  DeepLinkService? _deepLinks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame: the platform channel and the clipboard are both
    // async, and a link arriving mid-build must not rebuild the tree from under
    // the framework.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startLinkIntake());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final intake = context.read<LinkIntakeService>();
    if (!identical(intake, _intake)) {
      _intake?.removeListener(_onLinkRequested);
      _intake = intake..addListener(_onLinkRequested);
    }
    _offer = context.read<ClipboardLinkOffer>();
    _deepLinks = context.read<DeepLinkService>();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intake?.removeListener(_onLinkRequested);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The clipboard can only be read while the app is in the foreground, so
    // every return to it is a chance to offer a freshly copied link.
    if (state == AppLifecycleState.resumed) {
      _offer?.check();
    }
  }

  /// Reads the launch link once, listens for warm ones, then offers the
  /// clipboard. A launch that already carries a link skips the offer: the user
  /// asked for that link, not for another one.
  Future<void> _startLinkIntake() async {
    final deepLinks = _deepLinks;
    if (deepLinks == null) return;
    deepLinks.onLink((url) => _intake?.submit(url, source: LinkSource.deepLink));
    final launchLink = await deepLinks.initialLink();
    if (!mounted) return;
    if (launchLink != null) {
      _intake?.submit(launchLink, source: LinkSource.deepLink);
      return;
    }
    await _offer?.check();
  }

  void _onLinkRequested() {
    if (!mounted) return;
    setState(() => _selectedIndex = _linkTabIndex);
  }

  void _pasteOfferedLink() {
    final url = _offer?.take();
    if (url == null) return;
    _intake?.submit(url, source: LinkSource.clipboard);
  }

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openUrlInBrowser(String url) {
    context.read<BrowserCoordinator>().openUrl(url);
    setState(() => _selectedIndex = _browserTabIndex);
  }

  void _onDownloadQueued() {
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.addedToDownloadQueue),
        action: SnackBarAction(
          label: l10n.view,
          onPressed: _showDownloadsTab,
        ),
      ),
    );
  }

  void _showDownloadsTab() {
    setState(() {
      _downloadsTabNonce++;
      _selectedIndex = 3;
    });
  }

  Future<void> _playDownloadedTask(
    DownloadTask task,
    List<DownloadTask> playlist,
  ) async {
    // A downloaded photo opens as a preview: handing it to the video player
    // only ever produced a playback error.
    if (task.isImage) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: InteractiveViewer(
                  child: _SavedPhoto(task: task),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  task.mediaTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }
    final player = context.read<PlayerControllerService>();
    await player.playDownloadedTask(
      task,
      playlist: playlist,
      startMinimized: false,
    );
    if (!mounted) return;
    await FullPlayerScreen.open(context);
  }

  Future<void> _expandMiniPlayer() async {
    final player = context.read<PlayerControllerService>();
    player.expand();
    await FullPlayerScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    // select, not watch: the manager notifies while a transfer runs, and the
    // whole IndexedStack must not rebuild for a number that rarely changes.
    final activeDownloads = context.select<DownloadManagerService, int>(
      (manager) => manager.activeBadgeCount,
    );
    final browserDetected = context.watch<BrowserCoordinator>().detectedCount;
    final offer = context.watch<ClipboardLinkOffer>();
    final l10n = context.l10n;

    return Scaffold(
      body: Column(
        children: [
          if (offer.hasOffer)
            ClipboardLinkBanner(
              url: offer.url!,
              onPaste: _pasteOfferedLink,
              onDismiss: offer.dismiss,
            ),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                HomeScreen(
                  onOpenUrlInBrowser: _openUrlInBrowser,
                  onDownloadQueued: _onDownloadQueued,
                  onOpenDownloads: _showDownloadsTab,
                  onPlayTask: _playDownloadedTask,
                ),
                LinkScreen(onOpenDownloads: _showDownloadsTab),
                // Built while the tab is on screen and dropped when it is not: a
                // live WebView holds a Chromium instance and its page timers.
                _selectedIndex == _browserTabIndex
                    ? BrowserScreen(onDownloadQueued: _onDownloadQueued)
                    : const SizedBox.shrink(),
                DownloadsScreen(
                  key: ValueKey('downloads_tab_$_downloadsTabNonce'),
                  onPlayTask: _playDownloadedTask,
                ),
                _selectedIndex == _settingsTabIndex
                    ? const SettingsScreen()
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayerBar(onExpand: _expandMiniPlayer),
          AppBottomBar(
            selectedIndex: _selectedIndex,
            onSelected: _selectTab,
            items: [
              AppBottomBarItem(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home_rounded,
                label: l10n.navHome,
              ),
              AppBottomBarItem(
                icon: Icons.link_rounded,
                selectedIcon: Icons.link_rounded,
                label: l10n.navLink,
              ),
              AppBottomBarItem(
                icon: Icons.language_outlined,
                selectedIcon: Icons.language_rounded,
                label: l10n.navBrowser,
                badgeCount: browserDetected,
                badgeLabel: l10n.foundOnPage(browserDetected),
              ),
              AppBottomBarItem(
                icon: Icons.folder_outlined,
                selectedIcon: Icons.folder_rounded,
                label: l10n.navMyFiles,
                badgeCount: activeDownloads,
                badgeLabel: l10n.downloadingCount(activeDownloads),
              ),
              AppBottomBarItem(
                icon: Icons.person_outline_rounded,
                selectedIcon: Icons.person_rounded,
                label: l10n.navMe,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The downloaded photo itself.
///
/// A plain path opens with [Image.file]; a MediaStore entry has to be read as
/// bytes first, which is what the platform channel is for.
class _SavedPhoto extends StatelessWidget {
  const _SavedPhoto({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context) {
    const failed = Padding(
      padding: EdgeInsets.all(24),
      child: Text('That photo could not be opened.'),
    );
    if (!task.isContentUri) {
      return Image.file(
        File(task.savePath),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => failed,
      );
    }
    return FutureBuilder<Uint8List?>(
      future: SavedFileService().readBytes(task),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          );
        }
        if (bytes == null) return failed;
        return Image.memory(bytes, fit: BoxFit.contain, errorBuilder: (_, _, _) => failed);
      },
    );
  }
}
