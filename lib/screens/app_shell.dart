import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../models/media_item.dart';
import '../services/download_manager_service.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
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
  int _selectedIndex = 0;
  bool _hasOpenedBrowser = false;
  int _downloadsInitialTab = 0;
  int _downloadsTabNonce = 0;

  void _openUrlInBrowser(String url) {
    context.read<BrowserCoordinator>().openUrl(url);
    setState(() {
      _hasOpenedBrowser = true;
      _selectedIndex = 2;
    });
  }

  void _onDownloadQueued() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Added to download queue'),
        action: SnackBarAction(
          label: 'View',
          textColor: AppTheme.accentGold,
          onPressed: () {
            setState(() {
              _downloadsInitialTab = 0;
              _downloadsTabNonce++;
              _selectedIndex = 3;
            });
          },
        ),
      ),
    );
  }

  Future<void> _playMediaItem(MediaItem item, List<MediaItem> playlist) async {
    final player = context.read<PlayerControllerService>();
    await player.playMediaItem(item, playlist: playlist, startMinimized: false);
    if (!mounted) return;
    await FullPlayerScreen.open(context);
  }

  Future<void> _playDownloadedTask(
    DownloadTask task,
    List<DownloadTask> playlist,
  ) async {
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
    final activeDownloads =
        context.watch<DownloadManagerService>().activeBadgeCount;
    final browserDetected = context.watch<BrowserCoordinator>().detectedCount;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            onOpenUrlInBrowser: _openUrlInBrowser,
            onPlayItem: _playMediaItem,
            onDownloadQueued: _onDownloadQueued,
          ),
          const LinkScreen(),
          _hasOpenedBrowser
              ? BrowserScreen(onDownloadQueued: _onDownloadQueued)
              : const SizedBox.shrink(),
          DownloadsScreen(
            key: ValueKey('downloads_tab_$_downloadsTabNonce'),
            initialTabIndex: _downloadsInitialTab,
            onPlayTask: _playDownloadedTask,
          ),
          SettingsScreen(
            onOpenPrivateVault: () {
              setState(() {
                _downloadsInitialTab = 2;
                _downloadsTabNonce++;
                _selectedIndex = 3;
              });
            },
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayerBar(onExpand: _expandMiniPlayer),
          NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() {
                if (index == 2) {
                  _hasOpenedBrowser = true;
                }
                _selectedIndex = index;
              });
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon:
                    Icon(Icons.home_rounded, color: AppTheme.primaryRed),
                label: 'Home',
              ),
              const NavigationDestination(
                icon: Icon(Icons.link_rounded),
                selectedIcon: Icon(Icons.link_rounded, color: AppTheme.primaryRed),
                label: 'Link',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: browserDetected > 0,
                  label: Text('$browserDetected'),
                  child: const Icon(Icons.language_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: browserDetected > 0,
                  label: Text('$browserDetected'),
                  child: const Icon(
                    Icons.language_rounded,
                    color: AppTheme.primaryRed,
                  ),
                ),
                label: 'Browser',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: activeDownloads > 0,
                  label: Text('$activeDownloads'),
                  child: const Icon(Icons.download_for_offline_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: activeDownloads > 0,
                  label: Text('$activeDownloads'),
                  child: const Icon(
                    Icons.download_for_offline_rounded,
                    color: AppTheme.primaryRed,
                  ),
                ),
                label: 'My Files',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon:
                    Icon(Icons.person_rounded, color: AppTheme.primaryRed),
                label: 'Me',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
