import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/download_manager_service.dart';
import '../services/settings_service.dart';
import '../services/vault_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.onOpenPrivateVault,
  });

  final VoidCallback onOpenPrivateVault;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ({int publicBytes, int privateBytes, int publicCount, int privateCount})?
      _stats;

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

  Future<void> _showChangePinDialog(VaultService vault) async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change Vault PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current 4-digit PIN',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New 4-digit PIN',
                  border: OutlineInputBorder(),
                ),
              ),
              if (errorMsg != null)
                Text(
                  errorMsg!,
                  style: const TextStyle(color: AppTheme.primaryRed),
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
                final ok = await vault.changePin(oldCtrl.text, newCtrl.text);
                if (!ctx.mounted) return;
                if (ok) {
                  Navigator.of(ctx).pop();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Vault PIN updated')),
                  );
                } else {
                  setDialogState(() {
                    errorMsg = 'Current PIN incorrect or new PIN invalid.';
                  });
                }
              },
              child: const Text('Update PIN'),
            ),
          ],
        ),
      ),
    );
    oldCtrl.dispose();
    newCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final vault = context.watch<VaultService>();
    context.watch<DownloadManagerService>();
    final theme = Theme.of(context);

    final pubBytes = _stats?.publicBytes ?? 0;
    final privBytes = _stats?.privateBytes ?? 0;
    final totalBytes = pubBytes + privBytes;
    final pubRatio = totalBytes > 0 ? pubBytes / totalBytes : 0.0;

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
                        tooltip: 'Refresh storage meter',
                        onPressed: _refreshStats,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: totalBytes > 0 ? pubRatio : 0,
                      minHeight: 8,
                      backgroundColor: AppTheme.accentGold.withValues(alpha: 0.25),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppTheme.primaryRed,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Public: ${_stats?.publicCount ?? 0} (${FormatUtils.formatBytes(pubBytes)})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Vault: ${_stats?.privateCount ?? 0} (${FormatUtils.formatBytes(privBytes)})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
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
          _sectionLabel(context, 'Privacy & Vault'),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.pin_rounded,
                      color: AppTheme.accentGold),
                  title: Text(
                    vault.isPinConfigured
                        ? 'Change Vault PIN'
                        : 'Set Private Vault PIN',
                  ),
                  subtitle: Text(
                    vault.isPinConfigured
                        ? 'Update your 4-digit security code'
                        : 'Open Private Folder to create a 4-digit PIN',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    if (vault.isPinConfigured) {
                      _showChangePinDialog(vault);
                    } else {
                      widget.onOpenPrivateVault();
                    }
                  },
                ),
                if (vault.isPinConfigured && vault.isUnlocked) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_rounded),
                    title: const Text('Lock Vault Now'),
                    onTap: () {
                      vault.lock();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Private Vault locked')),
                      );
                    },
                  ),
                ],
                const Divider(height: 1),
                ListTile(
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
              ],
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
