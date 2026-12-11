
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/extractor_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';


/// Answers the first request with a 416 (what a stale .part earns) and then
/// with real bytes, so the retry path can be exercised without a network.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExtractorSites', () {
    test('routes the sites whose pages never expose HTML5 media', () {
      expect(
        ExtractorSites.match('https://m.youtube.com/watch?v=dQw4w9WgXcQ')?.name,
        'YouTube',
      );
      expect(
        ExtractorSites.match('https://music.youtube.com/watch?v=x')?.name,
        'YouTube',
      );
      expect(
        ExtractorSites.match('https://www.youtube.com/shorts/x')?.name,
        'YouTube',
      );
      expect(ExtractorSites.match('https://youtu.be/x')?.name, 'YouTube');
      expect(
        ExtractorSites.match('https://www.tiktok.com/@a/video/1')?.name,
        'TikTok',
      );
      expect(ExtractorSites.match('https://vm.tiktok.com/x/')?.name, 'TikTok');
      expect(ExtractorSites.match('https://x.com/a/status/1')?.name, 'X');
      expect(
        ExtractorSites.match('https://mobile.twitter.com/a/status/1')?.name,
        'X',
      );
      expect(
        ExtractorSites.match('https://web.facebook.com/watch/?v=1')?.name,
        'Facebook',
      );
      expect(ExtractorSites.match('https://fb.watch/x/')?.name, 'Facebook');
    });

    test('leaves ordinary pages to the HTML5 scan', () {
      expect(ExtractorSites.match('https://archive.org/details/movies'), isNull);
      expect(
        ExtractorSites.match('https://commons.wikimedia.org/wiki/File:X.webm'),
        isNull,
      );
      expect(ExtractorSites.match('https://example.com/clip.mp4'), isNull);
      expect(ExtractorSites.match('not a url'), isNull);
      expect(ExtractorSites.match(''), isNull);
    });

    test('does not match hosts that only look like a supported site', () {
      expect(ExtractorSites.match('https://notyoutube.com/watch?v=1'), isNull);
      expect(
        ExtractorSites.match('https://youtube.com.evil.example/watch?v=1'),
        isNull,
      );
      expect(
        ExtractorSites.match('https://x.com.evil.example/a/status/1'),
        isNull,
      );
      expect(ExtractorSites.match('https://fakex.com/a/status/1'), isNull);
    });
  });

  group('ExtractorResultMedia', () {
    ExtractorResult result(Map<String, dynamic> overrides) =>
        ExtractorResult.fromMap({
          'title': 'A clip',
          'author': 'someone',
          'thumbnailUrl': 'https://example.invalid/t.jpg',
          'site': 'TikTok',
          'logLine': 'tiktok: 2 formats from page JSON',
          'durationSeconds': 42,
          'formats': [
            {
              'label': '720p MP4',
              'url': 'https://example.invalid/v.mp4',
              'container': 'mp4',
              'mime': 'video/mp4',
              'kind': 'video',
              'quality': '720p',
              'sizeBytes': 1024,
              'headers': {'Referer': 'https://www.tiktok.com/', 'User-Agent': 'x'},
            },
            {
              'label': '',
              'url': 'https://example.invalid/a.m4a',
              'container': 'm4a',
              'mime': 'audio/mp4',
              'kind': 'audio',
              'quality': '',
              'sizeBytes': 0,
            },
            {'label': 'broken', 'url': '', 'container': 'mp4', 'kind': 'video'},
          ],
          ...overrides,
        });

    test('maps formats and keeps the headers the site needs', () {
      final item = result({}).toMediaItem(
        siteName: 'TikTok',
        url: 'https://www.tiktok.com/@a/video/1',
      );

      expect(item, isNotNull);
      expect(item!.title, 'A clip');
      expect(item.author, 'someone');
      expect(item.sourceName, 'TikTok');
      expect(item.durationSeconds, 42);
      expect(item.pageUrl, 'https://www.tiktok.com/@a/video/1');
      // The empty-url entry is dropped.
      expect(item.formats, hasLength(2));

      expect(item.formats.first.container, 'mp4');
      expect(item.formats.first.qualityBadge, '720p');
      expect(item.formats.first.sizeBytes, 1024);
      expect(item.formats.first.headers, {
        'Referer': 'https://www.tiktok.com/',
        'User-Agent': 'x',
      });
      expect(item.formats.first.requiresAudioExtraction, isFalse);
      expect(item.previewStreamUrl, 'https://example.invalid/v.mp4');

      // Missing label falls back to the container, 0 size becomes unknown.
      expect(item.formats[1].isAudio, isTrue);
      expect(item.formats[1].label, 'M4A');
      expect(item.formats[1].sizeBytes, isNull);
      expect(item.formats[1].headers, isEmpty);
    });

    test('falls back to the site name when the extractor sends none', () {
      final item = result({
        'title': '',
        'author': '',
        'site': '',
        'durationSeconds': 0,
      }).toMediaItem(siteName: 'YouTube', url: 'https://youtu.be/x');

      expect(item, isNotNull);
      expect(item!.title, 'YouTube');
      expect(item.author, 'YouTube');
      expect(item.sourceName, 'YouTube');
      expect(item.durationSeconds, isNull);
    });

    test('returns null when nothing is downloadable', () {
      final item = result({
        'formats': [
          {'label': 'broken', 'url': '', 'container': 'mp4', 'kind': 'video'},
        ],
      }).toMediaItem(siteName: 'YouTube', url: 'https://youtu.be/x');

      expect(item, isNull);
    });
  });

  group('Image posts', () {
    test('an image format is mapped to an image, not a video', () {
      final format = ExtractorFormat.fromMap({
        'label': 'Photo',
        'url': 'https://example.invalid/photo.jpg',
        'container': 'jpg',
        'kind': 'image',
        'quality': '1080x1920',
        'sizeBytes': 12345,
        'headers': <String, String>{},
      });

      expect(format.isImage, isTrue);
      expect(format.isAudio, isFalse);
    });

  });

  group('FormatPickerSheet', () {
    testWidgets('lists the audio and video formats of an item', (tester) async {
      const item = MediaItem(
        id: 'BigBuckBunny_124',
        title: 'Big Buck Bunny (Blender Open Movie)',
        author: 'Blender Foundation',
        thumbnailUrl: 'https://example.test/thumb.jpg',
        sourceName: 'example.test',
        formats: [
          // A real audio stream. An "extract the audio out of this video"
          // option is not offered any more: the engine fetches streams, it
          // cannot transcode one out of a video.
          MediaFormatOption(
            id: 'bbb_m4a',
            label: 'Audio M4A',
            container: 'm4a',
            isAudio: true,
            requiresAudioExtraction: false,
            url: 'https://example.test/bbb.m4a',
            sizeBytes: 8663000,
            qualityBadge: 'M4A',
          ),
          MediaFormatOption(
            id: 'bbb_mp4_hd',
            label: '720p Surround MP4',
            container: 'mp4',
            isAudio: false,
            requiresAudioExtraction: false,
            url: 'https://example.test/bbb.mp4',
            height: 720,
            sizeBytes: 61878609,
            qualityBadge: 'HD',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          // The sheet reads its strings from the app's localizations.
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const <Locale>[Locale('en')],
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      FormatPickerSheet.show(context, item: item),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // One row per resolution, the audio option in its own section, and a
      // single button that names the selection.
      expect(find.byKey(const Key('format_row_720')), findsOneWidget);
      expect(find.text('Audio only'), findsOneWidget);
      expect(find.text('video only, no sound'), findsNothing);
      // The button isolates the Latin description, so match past the marks.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              (widget.data ?? '')
                  .replaceAll('\u2066', '')
                  .replaceAll('\u2069', '')
                  .contains('Download 720p MP4'),
        ),
        findsOneWidget,
      );
    });
  });

  group('SnapMediaApp widget tests', () {
    testWidgets(
      'renders tabs, an empty home, and the theme toggle',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final settings = SettingsService();
        await settings.init(prefs);

        final downloads = DownloadManagerService(
          settingsService: settings,
        );
        await downloads.init(prefs);

        await tester.pumpWidget(
          SnapMediaApp(
            settingsService: settings,
            downloadManager: downloads,
          ),
        );
        await tester.pumpAndSettle();

        // Verify all 4 primary bottom navigation tabs exist.
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Browser'), findsOneWidget);
        expect(find.text('My Files'), findsOneWidget);
        expect(find.text('Me'), findsOneWidget);

        // Home no longer shows a curated feed; with nothing searched it is empty.
        expect(find.text('Big Buck Bunny (Blender Open Movie)'), findsNothing);

        // My Files keeps its two tabs, and the private folder is gone.
        await tester.tap(find.text('My Files'));
        await tester.pumpAndSettle();
        expect(find.text('Downloading (0)'), findsOneWidget);
        expect(find.text('Downloaded (0)'), findsOneWidget);
        expect(find.text('Private Folder'), findsNothing);
        expect(find.text('No active downloads'), findsOneWidget);

        // Navigate to Me tab and toggle Night Mode -> Standard Light Mode.
        await tester.tap(find.text('Me'));
        await tester.pumpAndSettle();
        expect(settings.isDarkMode, isTrue);

        final themeSwitch = find.byKey(const Key('theme_mode_switch'));
        await tester.ensureVisible(themeSwitch);
        await tester.tap(themeSwitch);
        await tester.pumpAndSettle();
        expect(settings.isDarkMode, isFalse);
      },
    );
  });
}
