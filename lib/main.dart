import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_localizations.dart';
import 'screens/app_shell.dart';
import 'screens/browser_screen.dart';
import 'services/download_manager_service.dart';
import 'services/direct_url_inspector.dart';
import 'services/extractor_service.dart';
import 'services/player_controller_service.dart';
import 'services/settings_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final settingsService = SettingsService();
  await settingsService.init(prefs);

  final downloadManager = DownloadManagerService(
    settingsService: settingsService,
  );
  await downloadManager.init(prefs);

  runApp(
    SnapMediaApp(
      settingsService: settingsService,
      downloadManager: downloadManager,
    ),
  );
}

class SnapMediaApp extends StatelessWidget {
  const SnapMediaApp({
    super.key,
    required this.settingsService,
    required this.downloadManager,
  });

  final SettingsService settingsService;
  final DownloadManagerService downloadManager;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settingsService),
        ChangeNotifierProvider<DownloadManagerService>.value(
          value: downloadManager,
        ),
        ChangeNotifierProvider<PlayerControllerService>(
          create: (_) => PlayerControllerService(),
        ),
        ChangeNotifierProvider<BrowserCoordinator>(
          create: (_) => BrowserCoordinator(),
        ),
        Provider<DirectUrlInspector>(
          create: (_) => DirectUrlInspector(),
        ),
        // My Files reads the engine's own download history through this, so a
        // file the share sheet saved shows up beside the app's own downloads.
        Provider<ExtractorService>(
          create: (_) => ExtractorService(),
        ),
      ],
      child: Consumer<SettingsService>(
        builder: (context, settings, _) {
          return MaterialApp(
            onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settings.themeMode,
            // Arabic first in the resolution order would make every unmatched
            // device language fall back to Arabic, so English stays first and
            // an Arabic phone still resolves to `ar`.
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            // English only: an Arabic system language resolves to English
            // rather than to an Arabic layout.
            supportedLocales: const <Locale>[Locale('en')],
            home: const AppShell(),
          );
        },
      ),
    );
  }
}
