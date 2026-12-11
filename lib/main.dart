import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/app_shell.dart';
import 'screens/browser_screen.dart';
import 'services/clipboard_link_offer.dart';
import 'services/deep_link_service.dart';
import 'services/download_manager_service.dart';
import 'services/direct_url_inspector.dart';
import 'services/link_intake_service.dart';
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
    this.linkIntake,
    this.clipboardOffer,
    this.deepLinks,
  });

  final SettingsService settingsService;
  final DownloadManagerService downloadManager;

  /// Link intake. Tests pass their own; the app builds the real ones.
  final LinkIntakeService? linkIntake;
  final ClipboardLinkOffer? clipboardOffer;
  final DeepLinkService? deepLinks;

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
        ChangeNotifierProvider<LinkIntakeService>(
          create: (_) => linkIntake ?? LinkIntakeService(),
        ),
        ChangeNotifierProvider<ClipboardLinkOffer>(
          create: (_) => clipboardOffer ?? ClipboardLinkOffer(),
        ),
        Provider<DeepLinkService>(
          create: (_) => deepLinks ?? DeepLinkService(),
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
