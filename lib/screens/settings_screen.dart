import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../l10n/l10n.dart';
import '../services/download_manager_service.dart';
import '../services/settings_service.dart';
import 'help_screen.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/text_isolation.dart';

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
    final options = <int, String>{
      0: context.l10n.unlimited,
      512: '512 KB/s',
      1024: '1 MB/s',
      2048: '2 MB/s',
      5120: '5 MB/s',
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(ctx.l10n.maxSpeedTitle),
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
        title: Text(ctx.l10n.maxConcurrentTitle),
        children: [1, 2, 3, 4].map((count) {
          return ListTile(
            title: Text(ctx.l10n.simultaneousDownloads(count)),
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
    final l10n = context.l10n;

    final storedBytes = _stats?.totalBytes ?? 0;
    final storedCount = _stats?.totalCount ?? 0;

    final speedLabel = settings.speedLimitKbps == 0
        ? l10n.unlimited
        : settings.speedLimitKbps >= 1024
            ? l10n.megabytesPerSecond(
                (settings.speedLimitKbps / 1024).toStringAsFixed(0),
              )
            : l10n.kilobytesPerSecond('${settings.speedLimitKbps}');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.settingsTitle,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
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
                          l10n.offlineMediaStorage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.refreshStorageTotal,
                        onPressed: _refreshStats,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.storageSummary(
                      storedCount,
                      isolateLtr(
                        FormatUtils.formatBytes(
                          storedBytes,
                          unknown: l10n.unknownSize,
                        ),
                      ),
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, l10n.appearance),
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
              title: Text(l10n.nightMode),
              subtitle: Text(
                settings.isDarkMode
                    ? l10n.darkThemeActive
                    : l10n.lightThemeActive,
              ),
              value: settings.isDarkMode,
              onChanged: (dark) => settings.setThemeMode(
                dark ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, l10n.downloadManager),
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
                  title: Text(l10n.wifiOnlyDownloads),
                  subtitle: Text(l10n.wifiOnlySubtitle),
                  value: settings.wifiOnly,
                  onChanged: (value) => _setWifiOnly(settings, value),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.speed_rounded),
                  title: Text(l10n.maxSpeedLimit),
                  subtitle: Text(speedLabel),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showSpeedLimitDialog(settings),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.layers_rounded),
                  title: Text(l10n.concurrentDownloads),
                  subtitle: Text(
                    l10n.parallelTasks(settings.maxConcurrentDownloads),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showConcurrentDialog(settings),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, 'Help'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: ListTile(
              leading: Icon(
                Icons.help_outline_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text('How to use SnapMedia'),
              subtitle: const Text(
                'What works, how to pick a format, and where files go',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const HelpScreen()),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(context, l10n.aboutSection),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined,
                  color: AppTheme.primaryRed),
              title: Text(l10n.aboutVersion('1.1.0')),
              subtitle: Text(l10n.aboutBody),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, bottom: 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
