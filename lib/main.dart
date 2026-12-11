import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/app_shell.dart';
import 'screens/browser_screen.dart';
import 'services/download_manager_service.dart';
import 'services/open_media_api_service.dart';
import 'services/player_controller_service.dart';
import 'services/settings_service.dart';
import 'services/vault_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final settingsService = SettingsService();
  await settingsService.init(prefs);

  final vaultService = VaultService();
  await vaultService.init(prefs);

  final downloadManager = DownloadManagerService(
    settingsService: settingsService,
    vaultService: vaultService,
  );
  await downloadManager.init(prefs);

  runApp(
    SnapMediaApp(
      settingsService: settingsService,
      vaultService: vaultService,
      downloadManager: downloadManager,
    ),
  );
}

class SnapMediaApp extends StatelessWidget {
  const SnapMediaApp({
    super.key,
    required this.settingsService,
    required this.vaultService,
    required this.downloadManager,
    this.apiService,
  });

  final SettingsService settingsService;
  final VaultService vaultService;
  final DownloadManagerService downloadManager;
  final OpenMediaApiService? apiService;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settingsService),
        ChangeNotifierProvider<VaultService>.value(value: vaultService),
        ChangeNotifierProvider<DownloadManagerService>.value(
          value: downloadManager,
        ),
        ChangeNotifierProvider<PlayerControllerService>(
          create: (_) => PlayerControllerService(),
        ),
        ChangeNotifierProvider<BrowserCoordinator>(
          create: (_) => BrowserCoordinator(),
        ),
        Provider<OpenMediaApiService>(
          create: (_) => apiService ?? OpenMediaApiService(),
        ),
      ],
      child: Consumer<SettingsService>(
        builder: (context, settings, _) {
          return MaterialApp(
            title: 'SnapMedia',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settings.themeMode,
            home: const AppShell(),
          );
        },
      ),
    );
  }
}
