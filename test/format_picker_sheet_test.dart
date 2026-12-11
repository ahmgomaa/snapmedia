import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';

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

/// Records the download the sheet asks for without touching the file system.
class RecordingDownloadManager extends DownloadManagerService {
  RecordingDownloadManager({required super.settingsService});

  final List<({MediaItem item, MediaFormatOption format, MediaFormatOption? audio})>
      enqueued = [];

  @override
  Future<DownloadTask> enqueueDownload({
    required MediaItem item,
    required MediaFormatOption format,
    MediaFormatOption? audio,
  }) async {
    enqueued.add((item: item, format: format, audio: audio));
    return DownloadTask(
      id: 'dl_${enqueued.length}',
      mediaTitle: item.title,
      thumbnailUrl: item.thumbnailUrl,
      sourceName: item.sourceName,
      formatLabel: format.label,
      container: format.container,
      isAudio: format.isAudio,
      requiresAudioExtraction: format.requiresAudioExtraction,
      url: format.url,
      savePath: '/tmp/${format.id}',
      status: DownloadStatus.queued,
      createdAt: DateTime.now(),
    );
  }
}

MediaFormatOption option({
  required String id,
  required String label,
  required bool isAudio,
  int? sizeBytes,
  String container = 'mp4',
  String? qualityBadge,
  int height = 0,
  bool hasAudio = true,
}) {
  return MediaFormatOption(
    id: id,
    label: label,
    container: container,
    isAudio: isAudio,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/$id',
    sizeBytes: sizeBytes,
    qualityBadge: qualityBadge,
    height: height,
    hasAudio: hasAudio,
  );
}

MediaItem itemWith(List<MediaFormatOption> formats) => MediaItem(
      id: 'item_1',
      title: 'A clip',
      author: 'Somebody',
      thumbnailUrl: '',
      sourceName: 'example.test',
      pageUrl: 'https://example.test/item_1',
      formats: formats,
    );

void main() {
  late SettingsService settings;
  late RecordingDownloadManager manager;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = SettingsService();
    await settings.init(prefs);
    manager = RecordingDownloadManager(settingsService: settings);
  });

  Future<void> openSheet(
    WidgetTester tester,
    MediaItem item, {
    VoidCallback? onDownloadStarted,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsService>.value(value: settings),
          ChangeNotifierProvider<DownloadManagerService>.value(value: manager),
        ],
        child: MaterialApp(
          // The sheet reads its strings from the app's localizations.
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const <Locale>[Locale('en')],
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => FormatPickerSheet.show(
                    context,
                    item: item,
                    onDownloadStarted: onDownloadStarted,
                  ),
                  child: const Text('open sheet'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open sheet'));
    await tester.pumpAndSettle();
  }

  testWidgets('starts on the best resolution and splits audio from video',
      (tester) async {
    final item = itemWith([
      option(
        id: 'v720',
        label: '720p MP4',
        isAudio: false,
        sizeBytes: 10485760,
        qualityBadge: '720p',
        height: 720,
      ),
      option(
        id: 'v360',
        label: '360p MP4',
        isAudio: false,
        sizeBytes: 5242880,
        qualityBadge: '360p',
        height: 360,
      ),
      option(id: 'a128', label: 'M4A Audio', isAudio: true, container: 'm4a'),
    ]);

    await openSheet(tester, item);

    // Each row is named for what the resolution means, not for the site's own
    // label, and the audio row says what it is.
    expect(find.text('HD'), findsOneWidget);
    expect(find.text('SD'), findsOneWidget);
    expect(find.text('Audio only'), findsOneWidget);
    expect(find.text('MP4  ·  with sound'), findsNWidgets(2));

    // The best option is already selected and carries the badge.
    expect(find.text('Recommended'), findsOneWidget);
    // The footer carries the choice: size, then what it is.
    expect(find.text('10.0 MB'), findsNWidgets(2));
    expect(find.text('720p MP4'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);

    await tester.tap(find.byKey(const Key('format_row_360')));
    await tester.pumpAndSettle();

    expect(find.text('360p MP4'), findsOneWidget);
    expect(find.text('5.0 MB'), findsNWidgets(2));
  });

  testWidgets('shows only the section that has formats', (tester) async {
    await openSheet(
      tester,
      itemWith([option(id: 'a1', label: 'MP3 Audio', isAudio: true)]),
    );

    expect(find.text('Audio only'), findsOneWidget);
    expect(find.text('HD'), findsNothing);
    expect(find.text('audio MP4'), findsOneWidget);
  });

  testWidgets('hides the audio section when the item has only video',
      (tester) async {
    await openSheet(
      tester,
      itemWith([
        option(
          id: 'v1',
          label: '1080p MP4',
          isAudio: false,
          height: 1080,
        ),
      ]),
    );

    expect(find.text('Audio only'), findsNothing);
    expect(find.text('Full HD'), findsOneWidget);
    expect(find.text('1080p MP4'), findsOneWidget);
  });

  testWidgets('explains an item with nothing downloadable', (tester) async {
    await openSheet(tester, itemWith(const []));

    expect(
      find.text(
        'No downloadable video, audio or photo file was found for this item.',
      ),
      findsOneWidget,
    );
    expect(find.text('Select a format'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('downloads the selected format and closes the sheet',
      (tester) async {
    var started = 0;
    await openSheet(
      tester,
      itemWith([
        option(
          id: 'v720',
          label: '720p MP4',
          isAudio: false,
          sizeBytes: 1024,
          height: 720,
        ),
        option(id: 'a1', label: 'M4A Audio', isAudio: true, container: 'm4a'),
      ]),
      onDownloadStarted: () => started++,
    );

    await tester.tap(find.byKey(const Key('format_option_a1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('format_picker_download')));
    await tester.pumpAndSettle();

    expect(manager.enqueued, hasLength(1));
    expect(manager.enqueued.single.format.id, 'a1');
    expect(manager.enqueued.single.item.title, 'A clip');
    expect(started, 1);
    expect(find.text('Audio only'), findsNothing,
        reason: 'the sheet closes once the download is queued');
  });
}
