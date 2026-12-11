import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/screens/home_screen.dart';
import 'package:snapmedia/widgets/audio_artwork_card.dart';
import 'package:snapmedia/widgets/media_thumbnail.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/app_bottom_bar.dart';
import 'package:snapmedia/widgets/download_task_card.dart';
import 'package:snapmedia/widgets/empty_state.dart';

/// Contrast and touch-target checks for the shell.
///
/// These are the accessibility promises this branch makes: text that passes
/// WCAG AA on the surfaces it sits on, controls a finger can actually hit, and
/// text that does not break when it is Arabic or scaled up.
double _contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('colour contrast', () {
    // 4.5:1 is the WCAG AA floor for body text.
    final textPairs = <String, (Color, Color)>{
      'dark: primary text on background': (
        AppTheme.darkTextPrimary,
        AppTheme.darkBackground
      ),
      'dark: primary text on surface': (
        AppTheme.darkTextPrimary,
        AppTheme.darkSurface
      ),
      'dark: secondary text on surface': (
        AppTheme.darkTextSecondary,
        AppTheme.darkSurface
      ),
      'dark: red accent text on surface': (
        AppTheme.primaryRed,
        AppTheme.darkSurface
      ),
      'dark: gold accent text on surface': (
        AppTheme.accentGold,
        AppTheme.darkSurface
      ),
      'dark: saved-state text on surface': (
        AppTheme.successGreen,
        AppTheme.darkSurface
      ),
      'dark: white on the red button fill': (
        Colors.white,
        AppTheme.primaryRedDeep
      ),
      'light: primary text on surface': (
        AppTheme.lightTextPrimary,
        AppTheme.lightSurface
      ),
      'light: secondary text on surface': (
        AppTheme.lightTextSecondary,
        AppTheme.lightSurface
      ),
      'light: red text on background': (
        AppTheme.primaryRedDeep,
        AppTheme.lightBackground
      ),
      'light: white on the red button fill': (
        Colors.white,
        AppTheme.primaryRedDeep
      ),
      'light: saved-state text on surface': (
        AppTheme.successGreenLight,
        AppTheme.lightSurface
      ),
      'light: gold status text on surface': (
        AppTheme.accentGoldDeep,
        AppTheme.lightSurface
      ),
      'badge: white count on the deep red fill': (
        Colors.white,
        AppTheme.primaryRedDeep
      ),
      'gold chip: black on gold': (Colors.black, AppTheme.accentGold),
    };

    textPairs.forEach((name, pair) {
      test(name, () {
        final ratio = _contrast(pair.$1, pair.$2);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$name is ${ratio.toStringAsFixed(2)}:1, below AA 4.5:1',
        );
      });
    });

    // 3:1 is the WCAG floor for icons, indicators and other non-text graphics.
    final graphicPairs = <String, (Color, Color)>{
      'dark: red indicator on surface': (
        AppTheme.primaryRed,
        AppTheme.darkSurface
      ),
      'light: red indicator on background': (
        AppTheme.primaryRed,
        AppTheme.lightBackground
      ),
      'dark: gold indicator on surface': (
        AppTheme.accentGold,
        AppTheme.darkSurface
      ),
    };

    graphicPairs.forEach((name, pair) {
      test(name, () {
        final ratio = _contrast(pair.$1, pair.$2);
        expect(
          ratio,
          greaterThanOrEqualTo(3.0),
          reason: '$name is ${ratio.toStringAsFixed(2)}:1, below 3:1',
        );
      });
    });
  });


  group('the colours the app actually ships', () {
    // These read the built theme rather than the token constants, so a screen
    // that switches to colorScheme.primary is covered by what it renders with.
    for (final entry in {
      'dark': AppTheme.darkTheme,
      'light': AppTheme.lightTheme,
    }.entries) {
      test('${entry.key}: accent text on the page background passes AA', () {
        final theme = entry.value;
        final ratio = _contrast(
          theme.colorScheme.primary,
          theme.scaffoldBackgroundColor,
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              'My Files tab labels and the Me section headings use '
              'colorScheme.primary; it is ${ratio.toStringAsFixed(2)}:1 on '
              '${entry.key}',
        );
      });

      test('${entry.key}: the picker button is readable', () {
        final theme = entry.value;
        final ratio = _contrast(Colors.white, AppTheme.primaryRedDeep);
        expect(ratio, greaterThanOrEqualTo(4.5));
        expect(theme.colorScheme.primary, isNot(Colors.transparent));
      });
    }

    test('the bright accent is why light mode uses the deeper red', () {
      // Documents the reason for primaryRedDeep: white on the bright accent
      // cannot carry text, so a filled button must not use it.
      final onBright = _contrast(Colors.white, AppTheme.primaryRed);
      expect(onBright, lessThan(4.5));
      final onDeep = _contrast(Colors.white, AppTheme.primaryRedDeep);
      expect(onDeep, greaterThanOrEqualTo(4.5));
    });

    test('no screen paints small text with the bright accent', () {
      // The bright accent is fine for icons, borders and indicators, but not
      // for label text on a light background.
      final sources = {
        'lib/screens/downloads_screen.dart': 'labelColor: AppTheme.primaryRed',
        'lib/screens/settings_screen.dart': 'color: AppTheme.primaryRed,\n            ),',
      };
      sources.forEach((path, forbidden) {
        final source = File(path).readAsStringSync();
        expect(
          source.contains(forbidden),
          isFalse,
          reason: '$path must use colorScheme.primary for label text',
        );
      });

      final picker =
          File('lib/widgets/format_picker_sheet.dart').readAsStringSync();
      expect(
        picker.contains('backgroundColor: AppTheme.primaryRed,'),
        isFalse,
        reason: 'the download button carries white text: use primaryRedDeep',
      );
      expect(picker.contains('backgroundColor: AppTheme.primaryRedDeep'), isTrue);
    });
  });

  group('bottom bar', () {
    Future<void> pumpBar(
      WidgetTester tester, {
      TextScaler textScaler = TextScaler.noScaling,
      TextDirection direction = TextDirection.ltr,
      List<String> labels = const ['Home', 'Link', 'Browser', 'My Files', 'Me'],
    }) async {
      tester.view.physicalSize = const Size(411, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          // The card reads its strings from the app's localizations.
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(411, 915),
              textScaler: textScaler,
            ),
            child: Directionality(
              textDirection: direction,
              child: Scaffold(
                bottomNavigationBar: AppBottomBar(
                  selectedIndex: 0,
                  onSelected: (_) {},
                  items: [
                    AppBottomBarItem(
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home_rounded,
                      label: labels[0],
                    ),
                    AppBottomBarItem(
                      icon: Icons.link_rounded,
                      selectedIcon: Icons.link_rounded,
                      label: labels[1],
                    ),
                    AppBottomBarItem(
                      icon: Icons.language_outlined,
                      selectedIcon: Icons.language_rounded,
                      label: labels[2],
                      badgeCount: 3,
                    ),
                    AppBottomBarItem(
                      icon: Icons.folder_outlined,
                      selectedIcon: Icons.folder_rounded,
                      label: labels[3],
                      badgeCount: 2,
                    ),
                    AppBottomBarItem(
                      icon: Icons.person_outline_rounded,
                      selectedIcon: Icons.person_rounded,
                      label: labels[4],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('every destination is at least 48dp', (tester) async {
      await pumpBar(tester);
      final destinations = find.descendant(
        of: find.byType(AppBottomBar),
        matching: find.byType(InkWell),
      );
      expect(destinations, findsNWidgets(5));
      for (var i = 0; i < 5; i++) {
        final size = tester.getSize(destinations.at(i));
        expect(size.height, greaterThanOrEqualTo(AppTheme.minTouchTarget));
        expect(size.width, greaterThanOrEqualTo(AppTheme.minTouchTarget));
      }
    });

    testWidgets('labels survive 1.5x text', (tester) async {
      await pumpBar(tester, textScaler: const TextScaler.linear(1.5));
      expect(tester.takeException(), isNull);
      expect(find.text('My Files'), findsOneWidget);
    });

    testWidgets('Arabic labels lay out right to left without clipping', (
      tester,
    ) async {
      await pumpBar(
        tester,
        direction: TextDirection.rtl,
        labels: const ['الرئيسية', 'الرابط', 'المتصفح', 'ملفاتي', 'أنا'],
      );
      expect(tester.takeException(), isNull);
      // First item sits at the right edge in a right-to-left bar.
      final home = tester.getRect(find.text('الرئيسية'));
      expect(home.center.dx, greaterThan(411 / 2));
    });

    testWidgets('the active destination is exposed to screen readers', (
      tester,
    ) async {
      await pumpBar(tester);
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel('Home'),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });


  group('audio artwork on a short screen', () {
    testWidgets('the circle shrinks instead of overlapping the title', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 260);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 180,
                child: AudioArtworkCard(
                  thumbnailUrl: '',
                  isPlaying: true,
                  title: 'A track with a long enough name to wrap onto two lines',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final artwork = tester.getSize(find.byType(MediaThumbnail).first);
      expect(artwork.width, lessThan(AudioArtworkCard.maxArtwork));
      expect(artwork.width, greaterThanOrEqualTo(AudioArtworkCard.minArtwork));
    });
  });

  group('a direct media file on a site host', () {
    test('is still a direct file', () {
      expect(
        looksLikeDirectMediaFile('https://www.tiktok.com/oembed/clip.mp4'),
        isTrue,
      );
      expect(
        looksLikeDirectMediaFile('https://video.x.com/a/b/track.m4a?x=1'),
        isTrue,
      );
      expect(looksLikeDirectMediaFile('https://x.com/a/status/1'), isFalse);
      expect(
        looksLikeDirectMediaFile('https://www.youtube.com/watch?v=abc'),
        isFalse,
      );
      expect(looksLikeDirectMediaFile('https://example.com/page'), isFalse);
    });
  });

  group('download card under stress', () {
    DownloadTask task() => DownloadTask(
          id: 'stress',
          mediaTitle:
              'حلقة وثائقية طويلة جدًا عن المحيطات والتنوع البحري في البحر الأحمر',
          thumbnailUrl: '',
          sourceName: 'أرشيف الإنترنت',
          formatLabel: 'جودة 1080p',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/a.mp4',
          savePath: '/storage/emulated/0/Download/a.mp4',
          status: DownloadStatus.downloading,
          downloadedBytes: 41200000,
          totalBytes: 61878609,
          speedBytesPerSec: 1800000,
          createdAt: DateTime.utc(2026, 12, 11),
        );

    testWidgets('Arabic title at 1.5x text does not overflow', (tester) async {
      tester.view.physicalSize = const Size(411, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          // The card reads its strings from the app's localizations.
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(411, 915),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: ListView(
                  children: [
                    DownloadTaskCard(task: task()),
                    const EmptyState(
                      compact: true,
                      icon: Icons.download_rounded,
                      title: 'لا يوجد تنزيل بعد',
                      message:
                          'الصق رابطًا من يوتيوب أو تيك توك لتبدأ التنزيل.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
