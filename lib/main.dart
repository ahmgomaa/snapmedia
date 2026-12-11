import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_localizations.dart';
import 'screens/app_shell.dart';
import 'screens/browser_screen.dart';
import 'screens/share_picker_screen.dart';
import 'services/clipboard_link_offer.dart';
import 'services/deep_link_service.dart';
import 'services/download_manager_service.dart';
import 'services/direct_url_inspector.dart';
import 'services/link_intake_service.dart';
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

  // A share from another app starts this process with a link; that path shows
  // the quality sheet over the sending app instead of the app shell.
  final sharedLink = await ShareBridge.initialLink();

  runApp(
    SnapMediaApp(
      settingsService: settingsService,
      downloadManager: downloadManager,
      sharedLink: sharedLink,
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
    this.sharedLink = '',
  });

  final SettingsService settingsService;
  final DownloadManagerService downloadManager;

  /// Link intake. Tests pass their own; the app builds the real ones.
  final LinkIntakeService? linkIntake;
  final ClipboardLinkOffer? clipboardOffer;
  final DeepLinkService? deepLinks;

  /// The link this launch was started with, when it came from the share
  /// target. Empty for a normal launch.
  final String sharedLink;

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
            home: sharedLink.isEmpty
                ? const AppShell()
                : SharePickerScreen(link: sharedLink),
          );
        },
      ),
    );
  }
}
