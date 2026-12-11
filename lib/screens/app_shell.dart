import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../l10n/l10n.dart';
import '../services/download_manager_service.dart';
import '../services/player_controller_service.dart';
import '../widgets/app_bottom_bar.dart';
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

class _AppShellState extends State<AppShell> {
  static const int _browserTabIndex = 2;
  static const int _settingsTabIndex = 4;

  int _selectedIndex = 0;
  int _downloadsTabNonce = 0;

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
                  child: Image.file(
                    File(task.savePath),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('That photo could not be opened.'),
                    ),
                  ),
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
    final l10n = context.l10n;

    return Scaffold(
      body: IndexedStack(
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
