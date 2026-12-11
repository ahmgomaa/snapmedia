import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/models/format_choices.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/extractor_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';

/// The eleven formats YouTube actually hands back for one video: muxed
/// progressive streams plus DASH streams, most of which are silent.
const List<MediaFormatOption> _youtubeFormats = [
  MediaFormatOption(
    id: '137',
    label: '1080p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/137.mp4',
    height: 1080,
    hasAudio: false,
    sizeBytes: 46137344,
    qualityBadge: '1080p',
    // What the extractor attaches: the AAC stream this row is joined with.
    audioUrl: 'https://example.invalid/140.m4a',
    audioMime: 'audio/mp4',
    audioExtension: 'm4a',
  ),
  MediaFormatOption(
    id: '22',
    label: '720p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/22.mp4',
    height: 720,
    hasAudio: true,
    sizeBytes: 24117248,
    qualityBadge: '720p',
  ),
  MediaFormatOption(
    id: '136',
    label: '720p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/136.mp4',
    height: 720,
    hasAudio: false,
    sizeBytes: 18874368,
    qualityBadge: '720p',
  ),
  MediaFormatOption(
    id: '135',
    label: '480p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/135.mp4',
    height: 480,
    hasAudio: false,
    sizeBytes: 10485760,
    qualityBadge: '480p',
  ),
  MediaFormatOption(
    id: '135w',
    label: '480p WEBM',
    container: 'webm',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/135.webm',
    height: 480,
    hasAudio: false,
    sizeBytes: 9437184,
    qualityBadge: '480p',
  ),
  MediaFormatOption(
    id: '18',
    label: '360p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/18.mp4',
    height: 360,
    hasAudio: true,
    sizeBytes: 8388608,
    qualityBadge: '360p',
  ),
  MediaFormatOption(
    id: '134',
    label: '360p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/134.mp4',
    height: 360,
    hasAudio: false,
    sizeBytes: 6291456,
    qualityBadge: '360p',
  ),
  MediaFormatOption(
    id: '134w',
    label: '360p WEBM',
    container: 'webm',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/134.webm',
    height: 360,
    hasAudio: false,
    sizeBytes: 5767168,
    qualityBadge: '360p',
  ),
  MediaFormatOption(
    id: '133',
    label: '240p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/133.mp4',
    height: 240,
    hasAudio: false,
    sizeBytes: 3145728,
    qualityBadge: '240p',
  ),
  MediaFormatOption(
    id: '160',
    label: '144p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/160.mp4',
    height: 144,
    hasAudio: false,
    sizeBytes: 1048576,
    qualityBadge: '144p',
  ),
  MediaFormatOption(
    id: '140',
    label: '128 kbps audio',
    container: 'm4a',
    isAudio: true,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/140.m4a',
    sizeBytes: 3145728,
    qualityBadge: '128 kbps',
  ),
];

MediaItem _item(List<MediaFormatOption> formats) => MediaItem(
      id: 'dQw4w9WgXcQ',
      title: 'Rick Astley - Never Gonna Give You Up (Official Video)',
      author: 'Rick Astley',
      thumbnailUrl: '',
      sourceName: 'YouTube',
      formats: formats,
    );

Future<void> _loadRealFonts() async {
  // A golden drawn with the test font is boxes; load the app's real faces so
  // the attached image is what a user would see.
  final fontDir = Directory(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}'
    '/bin/cache/artifacts/material_fonts',
  );
  if (!fontDir.existsSync()) return;
  final loader = FontLoader('Roboto');
  for (final name in [
    'Roboto-Regular.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
  ]) {
    final file = File('${fontDir.path}/$name');
    if (file.existsSync()) {
      loader.addFont(Future.value(file.readAsBytesSync().buffer.asByteData()));
    }
  }
  await loader.load();
  final icons = File('${fontDir.path}/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await iconLoader.load();
  }
}

/// The download button wraps the Latin description in a left-to-right isolate,
/// so exact text matching has to ignore those two marks.
Finder textIgnoringIsolates(String value) => find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          (widget.data ?? '')
              .replaceAll('\u2066', '')
              .replaceAll('\u2069', '')
              .contains(value),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FormatChoices', () {
    test('lists only resolutions that will produce a file with sound', () {
      final choices = FormatChoices.from(_youtubeFormats);

      // 1080p, 480p, 240p and 144p exist only as silent video streams, and the
      // engine cannot join a stream with audio yet, so they are not offered.
      expect(choices.video.map((c) => c.height), [720, 360]);
      expect(choices.audio, hasLength(1));
      expect(choices.video.every((c) => c.hasSound), isTrue);
    });

    test('collapses the containers of one resolution onto one row', () {
      final choices = FormatChoices.from(_youtubeFormats);
      final row360 = choices.video.firstWhere((c) => c.height == 360);
      expect(row360.containers, ['mp4']);
      expect(row360.streamIn('mp4').id, '18');
    });

    test('offers a resolution as one row when the engine can join streams', () {
      final choices = FormatChoices.from(_youtubeFormats, canMux: true);

      // Only the rows the extractor gave a pair for appear, plus the muxed
      // ones: 480p, 240p and 144p carry no pair in this fixture.
      expect(choices.video.map((c) => c.height), [1080, 720, 360]);
      // 1080p is a pair: its own video stream plus the attached audio stream.
      final row1080 = choices.video.firstWhere((c) => c.height == 1080);
      expect(row1080.isPair, isTrue);
      expect(row1080.audioForPair?.url, 'https://example.invalid/140.m4a');
      // The size is what the finished file will weigh, both streams together.
      expect(
        row1080.sizeOf(row1080.streamIn(null)),
        (row1080.streamIn(null).sizeBytes ?? 0) + 3145728,
      );
    });

    test('pairs a row with the stream the extractor attached, not the biggest', () {
      // Opus in a WebM box is the largest audio here but cannot be joined, so
      // the pair must fall back to the AAC stream.
      const opus = MediaFormatOption(
        id: '251',
        label: '160 kbps audio',
        container: 'webm',
        isAudio: true,
        requiresAudioExtraction: false,
        url: 'https://example.invalid/251.webm',
        sizeBytes: 9999999,
        qualityBadge: '160 kbps',
      );
      final choices = FormatChoices.from(
        [..._youtubeFormats, opus],
        canMux: true,
      );
      final row1080 = choices.video.firstWhere((c) => c.height == 1080);
      expect(row1080.audioForPair?.url, 'https://example.invalid/140.m4a');
      expect(row1080.audioForPair?.container, 'm4a');
    });

    test('does not offer a resolution the extractor left without a pair', () {
      const webmOnly = [
        MediaFormatOption(
          id: 'vp9',
          label: '1080p WEBM',
          container: 'webm',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/vp9.webm',
          height: 1080,
          hasAudio: false,
          sizeBytes: 5000,
        ),
        MediaFormatOption(
          id: 'aac',
          label: '128 kbps audio',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/aac.m4a',
          sizeBytes: 100,
        ),
      ];
      final choices = FormatChoices.from(webmOnly, canMux: true);
      expect(choices.video, isEmpty);
      expect(choices.audio, hasLength(1));
    });

    test('a pair row offers only the containers the engine can join', () {
      // The extractor paired the H.264 stream, but the same height also came
      // as WebM, which MediaMuxer cannot join with AAC. Offering it would queue
      // nothing when the engine refuses the pair.
      const mixed = [
        MediaFormatOption(
          id: 'h264',
          label: '720p MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/h264.mp4',
          height: 720,
          hasAudio: false,
          sizeBytes: 4000,
          audioUrl: 'https://example.invalid/aac.m4a',
          audioMime: 'audio/mp4',
          audioExtension: 'm4a',
        ),
        MediaFormatOption(
          id: 'vp9',
          label: '720p WEBM',
          container: 'webm',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/vp9.webm',
          height: 720,
          hasAudio: false,
          sizeBytes: 3800,
        ),
        MediaFormatOption(
          id: 'aac',
          label: '128 kbps audio',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/aac.m4a',
          sizeBytes: 100,
        ),
      ];

      final choices = FormatChoices.from(mixed, canMux: true);

      expect(choices.video, hasLength(1));
      expect(choices.video.single.isPair, isTrue);
      expect(
        choices.video.single.streams.map((stream) => stream.container),
        ['mp4'],
      );
    });

    test('does not offer to pull the audio out of a video', () {
      // The engine fetches streams; it has no extract-audio mode. Offering
      // that row would save the video under an .m4a name.
      const extractRow = [
        MediaFormatOption(
          id: 'extract',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: 'https://example.invalid/clip.mp4',
          sizeBytes: 9000,
        ),
        MediaFormatOption(
          id: 'native',
          label: '128 kbps audio',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/140.m4a',
          sizeBytes: 3000,
        ),
      ];

      final choices = FormatChoices.from(extractRow);

      expect(choices.audio.map((option) => option.id), ['native']);
    });

    test('site formats keep their height and audio flag on the way in', () {
      // The extractor reports these; dropping them collapsed every YouTube
      // resolution into one row and made silent streams look playable.
      final result = ExtractorResult(
        title: 'A clip',
        author: 'Somebody',
        thumbnailUrl: '',
        site: 'YouTube',
        logLine: '',
        formats: [
          ExtractorFormat.fromMap({
            'label': '720p MP4',
            'url': 'https://example.invalid/720.mp4',
            'container': 'mp4',
            'kind': 'video',
            'height': 720,
            'hasAudio': true,
            'sizeBytes': 1000,
            'headers': <String, String>{},
          }),
          ExtractorFormat.fromMap({
            'label': '1080p MP4',
            'url': 'https://example.invalid/1080.mp4',
            'container': 'mp4',
            'kind': 'video',
            'height': 1080,
            'hasAudio': false,
            'sizeBytes': 2000,
            'headers': <String, String>{},
          }),
        ],
      );

      final item = result.toMediaItem(siteName: 'YouTube', url: 'u');
      expect(item, isNotNull);
      final formats = item!.formats;
      expect(formats.map((f) => f.height), [720, 1080]);
      expect(formats.map((f) => f.hasAudio), [true, false]);
      // And with the silent one excluded, the picker shows only the 720p row.
      final choices = FormatChoices.from(formats);
      expect(choices.video.map((c) => c.height), [720]);
    });

    test('keeps unrelated clips apart when nothing reports a height', () {
      const clipA = MediaFormatOption(
        id: 'a',
        label: 'clip-a.mp4',
        container: 'mp4',
        isAudio: false,
        requiresAudioExtraction: false,
        url: 'https://example.invalid/a.mp4',
      );
      const clipB = MediaFormatOption(
        id: 'b',
        label: 'clip-b.mp4',
        container: 'mp4',
        isAudio: false,
        requiresAudioExtraction: false,
        url: 'https://example.invalid/b.mp4',
      );

      final choices = FormatChoices.from([clipA, clipB]);
      expect(choices.video, hasLength(2));
      expect(
        choices.video.map((c) => c.streamIn(null).id),
        containsAll(<String>['a', 'b']),
      );
    });

    test('recommends the best option at or below 1080p', () {
      // With muxing available the 1080p pair is the recommendation.
      expect(
        FormatChoices.from(_youtubeFormats, canMux: true)
            .recommended
            ?.stream
            .id,
        '137',
      );
      // Without it, the best muxed stream wins.
      expect(FormatChoices.from(_youtubeFormats).recommended?.stream.id, '22');
    });

    test('prefers a muxed stream even when only a high resolution exists', () {
      const only4k = [
        MediaFormatOption(
          id: '4k-silent',
          label: '2160p MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/4k.mp4',
          height: 2160,
          hasAudio: false,
          sizeBytes: 100,
        ),
        MediaFormatOption(
          id: '4k-muxed',
          label: '2160p MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://example.invalid/4k-muxed.mp4',
          height: 2160,
          hasAudio: true,
          sizeBytes: 200,
        ),
      ];
      final choices = FormatChoices.from(only4k);
      expect(choices.video, hasLength(1));
      expect(choices.recommended?.stream.id, '4k-muxed');
    });
  });

  group('FormatPickerSheet', () {
    late DownloadManagerService manager;

    setUp(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => Directory.systemTemp.path,
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);
      manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);
    });

    Future<void> pumpSheet(
      WidgetTester tester,
      MediaItem item, {
      Future<void> Function(MediaFormatOption, MediaFormatOption)?
          onMuxedDownload,
    }) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<DownloadManagerService>.value(
          value: manager,
          child: MaterialApp(
            // The sheet reads its strings from the app's localizations.
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: const <Locale>[Locale('en')],
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => FormatPickerSheet.show(
                      context,
                      item: item,
                      onMuxedDownload: onMuxedDownload,
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows one row per sound-capable resolution and one button',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSheet(tester, _item(_youtubeFormats));

      expect(find.byKey(const Key('format_row_720')), findsOneWidget);
      expect(find.byKey(const Key('format_row_360')), findsOneWidget);
      // Nothing that would produce a silent file is offered at all.
      expect(find.byKey(const Key('format_row_1080')), findsNothing);
      expect(find.byKey(const Key('format_row_480')), findsNothing);
      expect(find.byKey(const Key('format_row_240')), findsNothing);
      expect(find.byKey(const Key('format_row_144')), findsNothing);
      expect(find.textContaining('no sound'), findsNothing);
      expect(find.byKey(const Key('format_picker_download')), findsOneWidget);
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('720p MP4'), findsOneWidget);
    });

    testWidgets('selecting a resolution moves the button to it', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSheet(tester, _item(_youtubeFormats));
      await tester.tap(find.byKey(const Key('format_row_360')));
      await tester.pumpAndSettle();

      expect(find.text('360p MP4'), findsOneWidget);
    });

    testWidgets(
        'a resolution that needs joining is one plain row with the combined size',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSheet(
        tester,
        _item(_youtubeFormats),
        onMuxedDownload: (video, audio) async {},
      );

      // 1080p exists only as two streams; it is still one plain row.
      expect(find.byKey(const Key('format_row_1080')), findsOneWidget);
      expect(find.textContaining('no sound'), findsNothing);
      expect(find.textContaining('video only'), findsNothing);
      // 44.0 MB of video plus 3.0 MB of audio, shown as one figure, once in the
      // row and once under the download button.
      expect(find.text('47.0 MB'), findsNWidgets(2));
      expect(find.text('1080p MP4'), findsOneWidget);
    });

    testWidgets('golden: the sheet today, sound-only rows', tags: 'golden',
        (tester) async {
      await _loadRealFonts();
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSheet(tester, _item(_youtubeFormats));
      await expectLater(
        find.byType(FormatPickerSheet),
        matchesGoldenFile('goldens/format_picker_redesigned.png'),
      );
    });

    testWidgets('golden: the sheet once the engine can join streams',
        tags: 'golden', (tester) async {
      await _loadRealFonts();
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSheet(
        tester,
        _item(_youtubeFormats),
        onMuxedDownload: (video, audio) async {},
      );
      await expectLater(
        find.byType(FormatPickerSheet),
        matchesGoldenFile('goldens/format_picker_muxed.png'),
      );
    });
  });
}
