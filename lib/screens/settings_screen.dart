import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/download_manager_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ({int totalBytes, int totalCount})? _stats;

  @override
  void initState() {
    super.initState();
    _refreshStats();
  }

  Future<void> _refreshStats() async {
    final manager = context.read<DownloadManagerService>();
    final result = await manager.computeStorageStats();
    if (!mounted) return;
    setState(() => _stats = result);
  }

  Future<void> _setWifiOnly(SettingsService settings, bool value) async {
    final manager = context.read<DownloadManagerService>();
    await settings.setWifiOnly(value);
    if (!value) {
      // Turning the restriction off has to unpark what it parked.
      manager.resumeWaitingForWifiTasks();
    }
  }

  Future<void> _showSpeedLimitDialog(SettingsService settings) async {
    const options = <int, String>{
      0: 'Unlimited',
      512: '512 KB/s',
      1024: '1 MB/s',
      2048: '2 MB/s',
      5120: '5 MB/s',
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Max Download Speed'),
        children: options.entries.map((entry) {
          return ListTile(
            title: Text(entry.value),
            trailing: settings.speedLimitKbps == entry.key
                ? const Icon(Icons.check_rounded, color: AppTheme.primaryRed)
                : null,
            onTap: () {
              settings.setSpeedLimitKbps(entry.key);
              Navigator.of(ctx).pop();
            },
          );
        }).toList(),
      ),
    );
  }

  Future<void> _showConcurrentDialog(SettingsService settings) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Max Concurrent Downloads'),
        children: [1, 2, 3, 4].map((count) {
          return ListTile(
            title: Text('$count simultaneous download${count > 1 ? 's' : ''}'),
            trailing: settings.maxConcurrentDownloads == count
                ? const Icon(Icons.check_rounded, color: AppTheme.primaryRed)
                : null,
            onTap: () {
              settings.setMaxConcurrentDownloads(count);
              Navigator.of(ctx).pop();
            },
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final theme = Theme.of(context);

    final storedBytes = _stats?.totalBytes ?? 0;
    final storedCount = _stats?.totalCount ?? 0;

    final speedLabel = settings.speedLimitKbps == 0
        ? 'Unlimited'
        : settings.speedLimitKbps >= 1024
            ? '${(settings.speedLimitKbps / 1024).toStringAsFixed(0)} MB/s'
            : '${settings.speedLimitKbps} KB/s';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Me & Settings',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.sd_storage_rounded,
                          color: AppTheme.primaryRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Offline Media Storage',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh storage total',
                        onPressed: _refreshStats,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$storedCount file(s) · ${FormatUtils.formatBytes(storedBytes)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, 'Appearance'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: SwitchListTile(
              key: const Key('theme_mode_switch'),
              secondary: Icon(
                settings.isDarkMode
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
                color: AppTheme.accentGold,
              ),
              title: const Text('Night Mode'),
              subtitle: Text(
                settings.isDarkMode
                    ? 'Dark obsidian theme active'
                    : 'Standard light theme active',
              ),
              value: settings.isDarkMode,
              onChanged: (dark) => settings.setThemeMode(
                dark ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, 'Download Manager'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.wifi_rounded),
                  title: const Text('Wi-Fi Only Downloads'),
                  subtitle: const Text(
                    'Hold new downloads until Wi-Fi is available',
                  ),
                  value: settings.wifiOnly,
                  onChanged: (value) => _setWifiOnly(settings, value),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.speed_rounded),
                  title: const Text('Max Speed Limit'),
                  subtitle: Text(speedLabel),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showSpeedLimitDialog(settings),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.layers_rounded),
                  title: const Text('Concurrent Downloads'),
                  subtitle: Text(
                    '${settings.maxConcurrentDownloads} parallel task(s)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showConcurrentDialog(settings),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, 'Data'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: ListTile(
              leading: const Icon(Icons.history_toggle_off_rounded),
              title: const Text('Clear Search History'),
              subtitle: Text(
                '${settings.searchHistory.length} saved search term(s)',
              ),
              onTap: () async {
                await settings.clearSearchHistory();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Search history cleared')),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, 'About'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: const ListTile(
              leading: Icon(Icons.verified_user_outlined,
                  color: AppTheme.primaryRed),
              title: Text('SnapMedia v1.1.0 (Open Media Edition)'),
              subtitle: Text(
                'Built for offline playback and permitted Creative Commons, Internet Archive, Wikimedia Commons, and direct non-DRM HTML5 media streams.',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppTheme.primaryRed,
            ),
      ),
    );
  }
}
