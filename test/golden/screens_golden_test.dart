@Tags(['golden'])
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/app_bottom_bar.dart';
import 'package:snapmedia/widgets/download_task_card.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';
import 'package:snapmedia/widgets/empty_state.dart';
import 'package:snapmedia/widgets/section_header.dart';

import '../test_fonts.dart';

/// Screenshots of the shell, rendered by the real widget tree at phone size
/// (1080x2400 at 2.625x, the Pixel-class baseline).
///
/// Tagged `golden`, and `dart_test.yaml` skips that tag by default: pixel
/// comparisons depend on the font files and the renderer of the machine that
/// made them, so they must not fail an ordinary `flutter test` on a different
/// box. Run them on purpose:
///
///   flutter test --tags golden --run-skipped                 # compare
///   flutter test --tags golden --run-skipped --update-goldens # regenerate
///
/// Regenerate only after inspecting the change; a golden that fails on a real
/// layout regression should be fixed, not rewritten.
void main() {
  const phone = Size(1080, 2400);
  const dpr = 2.625;

  Future<void> pumpApp(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    ThemeMode themeMode = ThemeMode.dark,
  }) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(prefs);
    final sharedPrefs = await SharedPreferences.getInstance();

    final settings = SettingsService();
    await settings.init(sharedPrefs);
    await settings.setThemeMode(themeMode);

    final downloads = DownloadManagerService(settingsService: settings);
    await downloads.init(sharedPrefs);

    await tester.pumpWidget(
      SnapMediaApp(
        settingsService: settings,
        downloadManager: downloads,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A queue as the app restores it from disk: one task stopped part way, one
  /// finished file.
  Map<String, Object> seededQueue() => {
        'snapmedia_download_tasks': jsonEncode([
          {
            'id': 'dl_paused',
            'mediaTitle': 'Big Buck Bunny (Blender Open Movie)',
            'thumbnailUrl': '',
            'sourceName': 'Archive.org',
            'formatLabel': '720p Surround MP4',
            'container': 'mp4',
            'isAudio': false,
            'requiresAudioExtraction': false,
            'url': 'https://example.invalid/bbb.mp4',
            'savePath': '/storage/emulated/0/Download/bbb.mp4',
            'status': 'paused',
            'headers': <String, String>{},
            'downloadedBytes': 29701732,
            'totalBytes': 61878609,
            'speedBytesPerSec': 0,
            'errorMessage': null,
            'createdAt': '2026-12-11T09:12:00.000Z',
          },
          {
            'id': 'dl_done',
            'mediaTitle': 'Ambient Chill Acoustic Loop (Royalty Free)',
            'thumbnailUrl': '',
            'sourceName': 'Archive.org',
            'formatLabel': 'M4A Audio',
            'container': 'm4a',
            'isAudio': true,
            'requiresAudioExtraction': false,
            'url': 'https://example.invalid/loop.m4a',
            'savePath': '/storage/emulated/0/Download/loop.m4a',
            'status': 'completed',
            'headers': <String, String>{},
            'downloadedBytes': 4194304,
            'totalBytes': 4194304,
            'speedBytesPerSec': 0,
            'errorMessage': null,
            'createdAt': '2026-12-11T08:40:00.000Z',
          },
        ]),
      };

  testWidgets('home, nothing downloaded yet', (tester) async {
    await pumpApp(tester);
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('home_empty_dark.png'),
    );
  });

  testWidgets('home, queue restored with work in it', (tester) async {
    await pumpApp(tester, prefs: seededQueue());
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('home_queue_dark.png'),
    );
  });

  testWidgets('home, light theme', (tester) async {
    await pumpApp(tester, themeMode: ThemeMode.light);
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('home_empty_light.png'),
    );
  });

  testWidgets('link tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('link_tab_dark.png'),
    );
  });

  testWidgets('my files tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('My Files'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('my_files_dark.png'),
    );
  });

  testWidgets('me tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Me'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('me_tab_dark.png'),
    );
  });


  testWidgets('format picker at 360dp wide', (tester) async {
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        // The pieces below read their strings from the app's localizations.
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => FormatPickerSheet.show(
                  context,
                  item: _pickerItem,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('format_picker_360_dark.png'),
    );
  });

  testWidgets('home at 360dp wide', (tester) async {
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(seededQueue());
    final sharedPrefs = await SharedPreferences.getInstance();
    final settings = SettingsService();
    await settings.init(sharedPrefs);
    final downloads = DownloadManagerService(settingsService: settings);
    await downloads.init(sharedPrefs);

    await tester.pumpWidget(
      SnapMediaApp(
        settingsService: settings,
        downloadManager: downloads,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('home_360_dark.png'),
    );
  });

  testWidgets('download card, every state the queue can be in', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    final now = DateTime.utc(2026, 12, 11, 9, 12);
    DownloadTask task(
      String id,
      DownloadStatus status, {
      int downloaded = 0,
      int total = 0,
      int speed = 0,
      String? error,
      bool isAudio = false,
      String title = 'Big Buck Bunny (Blender Open Movie)',
      String format = '720p Surround MP4',
    }) {
      return DownloadTask(
        id: id,
        mediaTitle: title,
        thumbnailUrl: '',
        sourceName: 'Archive.org',
        formatLabel: format,
        container: 'mp4',
        isAudio: isAudio,
        requiresAudioExtraction: false,
        url: 'https://example.invalid/$id.mp4',
        savePath: '/storage/emulated/0/Download/$id.mp4',
        status: status,
        downloadedBytes: downloaded,
        totalBytes: total,
        speedBytesPerSec: speed,
        errorMessage: error,
        createdAt: now,
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        // The pieces below read their strings from the app's localizations.
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
        theme: AppTheme.darkTheme,
        home: Scaffold(
          appBar: AppBar(title: const Text('Download states')),
          body: ListView(
            children: [
              DownloadTaskCard(
                task: task(
                  'downloading',
                  DownloadStatus.downloading,
                  downloaded: 29701732,
                  total: 61878609,
                  speed: 2400000,
                ),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task('queued', DownloadStatus.queued, total: 61878609),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task(
                  'wifi',
                  DownloadStatus.waitingForWifi,
                  total: 61878609,
                ),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task(
                  'paused',
                  DownloadStatus.paused,
                  downloaded: 29701732,
                  total: 61878609,
                ),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task(
                  'extracting',
                  DownloadStatus.extractingAudio,
                  downloaded: 61878609,
                  total: 61878609,
                ),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task(
                  'failed',
                  DownloadStatus.failed,
                  downloaded: 1048576,
                  total: 61878609,
                  error: 'Connection closed before the file finished',
                ),
                onTogglePause: () {},
                onCancel: () {},
              ),
              DownloadTaskCard(
                task: task(
                  'done',
                  DownloadStatus.completed,
                  downloaded: 4194304,
                  total: 4194304,
                  isAudio: true,
                  title: 'Ambient Chill Acoustic Loop (Royalty Free)',
                  format: 'M4A Audio',
                ),
                onPlay: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // Not pumpAndSettle: the "converting to audio" bar animates forever.
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('download_card_states_dark.png'),
    );
  });

  testWidgets('components under Arabic, right to left', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        // The pieces below read their strings from the app's localizations.
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
        theme: withArabicFallback(AppTheme.darkTheme),
        // The app's own labels in that golden are Arabic too, not English.
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(
              children: [
                const SectionHeader(
                  title: 'التنزيلات الجارية',
                  subtitle: 'ملف واحد قيد التنزيل وملف جاهز للمشاهدة',
                  icon: Icons.downloading_rounded,
                  actionLabel: 'عرض الكل',
                  onAction: _noop,
                ),
                DownloadTaskCard(
                  task: DownloadTask(
                    id: 'ar_task',
                    mediaTitle: 'حلقة وثائقية عن المحيطات مدتها ساعة كاملة',
                    thumbnailUrl: '',
                    sourceName: 'أرشيف الإنترنت',
                    formatLabel: 'جودة 1080p',
                    container: 'mp4',
                    isAudio: false,
                    requiresAudioExtraction: false,
                    url: 'https://example.invalid/ar.mp4',
                    savePath: '/storage/emulated/0/Download/ar.mp4',
                    status: DownloadStatus.downloading,
                    downloadedBytes: 41200000,
                    totalBytes: 61878609,
                    speedBytesPerSec: 1800000,
                    createdAt: DateTime.utc(2026, 12, 11, 9),
                  ),
                  onTogglePause: _noop,
                  onCancel: _noop,
                ),
                const Padding(
                  padding: EdgeInsets.all(AppTheme.gutter),
                  child: EmptyState(
                    compact: true,
                    icon: Icons.download_rounded,
                    title: 'لا يوجد تنزيل بعد',
                    message:
                        'الصق رابطًا من يوتيوب أو تيك توك لتبدأ التنزيل، وستجد الملفات في ملفاتي.',
                    actionLabel: 'لصق رابط',
                    onAction: _noop,
                  ),
                ),
              ],
            ),
            bottomNavigationBar: AppBottomBar(
              selectedIndex: 0,
              onSelected: (_) {},
              items: const [
                AppBottomBarItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: 'الرئيسية',
                ),
                AppBottomBarItem(
                  icon: Icons.link_rounded,
                  selectedIcon: Icons.link_rounded,
                  label: 'الرابط',
                ),
                AppBottomBarItem(
                  icon: Icons.language_outlined,
                  selectedIcon: Icons.language_rounded,
                  label: 'المتصفح',
                  badgeCount: 3,
                  badgeLabel: 'ثلاثة عناصر',
                ),
                AppBottomBarItem(
                  icon: Icons.folder_outlined,
                  selectedIcon: Icons.folder_rounded,
                  label: 'ملفاتي',
                  badgeCount: 2,
                  badgeLabel: 'تنزيلان',
                ),
                AppBottomBarItem(
                  icon: Icons.person_outline_rounded,
                  selectedIcon: Icons.person_rounded,
                  label: 'أنا',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('arabic_rtl_dark.png'),
    );
  }, skip: !arabicFontAvailable);
}

const _pickerItem = MediaItem(
      id: 'fixture',
      title: 'Big Buck Bunny (Blender Open Movie)',
      author: 'Blender Foundation',
      thumbnailUrl: '',
      sourceName: 'example.test',
      formats: [
        MediaFormatOption(
          id: 'a1',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: 'https://example.invalid/a.m4a',
          height: 0,
          hasAudio: true,
          sizeBytes: 8700000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'v1',
          label: '720p Surround MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/v.mp4',
          height: 720,
          sizeBytes: 61878609,
          qualityBadge: 'HD',
        ),
        MediaFormatOption(
          id: 'v2',
          label: '240p Fast MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/v2.mp4',
          height: 240,
          sizeBytes: 41300000,
          qualityBadge: 'FAST',
        ),
      ],
    );


void _noop() {}

/// Gives every text style an Arabic-capable fallback face so the Arabic golden
/// shows real glyphs instead of missing-glyph boxes. Test-only: the app itself
/// relies on the platform font, which already covers Arabic on device.
ThemeData withArabicFallback(ThemeData base) {
  const fallback = <String>['ArabicFallback'];
  TextTheme withFallback(TextTheme theme) =>
      theme.apply(fontFamilyFallback: fallback);

  WidgetStateProperty<TextStyle?>? buttonText(
    WidgetStateProperty<TextStyle?>? property,
  ) {
    if (property == null) return null;
    return WidgetStateProperty.resolveWith((states) {
      return property.resolve(states)?.copyWith(
            fontFamilyFallback: fallback,
          );
    });
  }

  return base.copyWith(
    textTheme: withFallback(base.textTheme),
    chipTheme: base.chipTheme.copyWith(
      labelStyle: base.chipTheme.labelStyle?.copyWith(
        fontFamilyFallback: fallback,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.filledButtonTheme.style?.copyWith(
        textStyle: buttonText(base.filledButtonTheme.style?.textStyle),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: base.textButtonTheme.style?.copyWith(
        textStyle: buttonText(base.textButtonTheme.style?.textStyle),
      ),
    ),
  );
}
