import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/extractor_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';


/// Answers the first request with a 416 (what a stale .part earns) and then
/// with real bytes, so the retry path can be exercised without a network.
class _RetryAfter416Adapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (calls == 1) {
      return ResponseBody.fromString('', 416);
    }
    return ResponseBody.fromBytes(
      List<int>.filled(32, 7),
      200,
      headers: {
        Headers.contentLengthHeader: ['32'],
        Headers.contentTypeHeader: ['video/mp4'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}


/// Hands back a body stream the test feeds by hand, so a transfer can be held
/// mid-flight while a pause and a resume land in the same tick.
class _ControlledAdapter implements HttpClientAdapter {
  final List<StreamController<Uint8List>> controllers = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final controller = StreamController<Uint8List>();
    controllers.add(controller);
    return ResponseBody(
      controller.stream,
      200,
      headers: {
        Headers.contentLengthHeader: ['32'],
        Headers.contentTypeHeader: ['video/mp4'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _taskJson({
  required String id,
  required String status,
  String createdAt = '2026-12-01T10:00:00.000Z',
}) =>
    {
      'id': id,
      'mediaTitle': id,
      'thumbnailUrl': '',
      'sourceName': 'example.test',
      'formatLabel': '720p MP4',
      'container': 'mp4',
      'isAudio': false,
      'requiresAudioExtraction': false,
      'url': 'https://example.invalid/$id.mp4',
      'savePath': '/tmp/snapmedia/$id.mp4',
      'status': status,
      'headers': <String, String>{},
      'downloadedBytes': 0,
      'totalBytes': 0,
      'speedBytesPerSec': 0,
      'errorMessage': null,
      'createdAt': createdAt,
    };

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

  group('DownloadManagerService', () {
    test('restores the saved file list and parks interrupted downloads', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          {
            'id': 'dl_done',
            'mediaTitle': 'Saved clip',
            'thumbnailUrl': '',
            'sourceName': 'example.test',
            'formatLabel': '720p MP4',
            'container': 'mp4',
            'isAudio': false,
            'requiresAudioExtraction': false,
            'url': 'https://example.invalid/clip.mp4',
            'savePath': '/tmp/snapmedia/clip.mp4',
            // Written by an older build, when downloads could be private.
            'isPrivate': true,
            'status': 'completed',
            'headers': {'Referer': 'https://example.invalid/'},
            'downloadedBytes': 2048,
            'totalBytes': 2048,
            'speedBytesPerSec': 0,
            'errorMessage': null,
            'createdAt': '2026-12-01T10:00:00.000Z',
          },
          {
            'id': 'dl_running',
            'mediaTitle': 'Half done',
            'thumbnailUrl': '',
            'sourceName': 'example.test',
            'formatLabel': '720p WebM',
            'container': 'webm',
            'isAudio': false,
            'requiresAudioExtraction': false,
            'url': 'https://example.invalid/half.webm',
            'savePath': '/tmp/snapmedia/half.webm',
            'status': 'downloading',
            'headers': <String, String>{},
            'downloadedBytes': 1024,
            'totalBytes': 4096,
            'speedBytesPerSec': 512,
            'errorMessage': null,
            'createdAt': '2026-12-01T11:00:00.000Z',
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();

      final settings = SettingsService();
      await settings.init(prefs);

      final manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);

      expect(manager.completedTasks, hasLength(1));
      expect(manager.completedTasks.single.mediaTitle, 'Saved clip');
      expect(manager.completedTasks.single.headers, {
        'Referer': 'https://example.invalid/',
      });

      expect(manager.activeQueueTasks, hasLength(1));
      expect(manager.activeQueueTasks.single.mediaTitle, 'Half done');
      expect(manager.activeQueueTasks.single.status, DownloadStatus.paused);
      expect(manager.activeQueueTasks.single.speedBytesPerSec, 0);
    });
  });


  group('DownloadManagerService load', () {
    test('skips one unreadable entry instead of wiping the list', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          _taskJson(id: 'dl_ok', status: 'completed'),
          {'id': 'dl_broken', 'status': 'completed', 'createdAt': 'not-a-date'},
          _taskJson(id: 'dl_ok_2', status: 'completed'),
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);

      final manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);

      expect(
        manager.completedTasks.map((t) => t.id),
        containsAll(<String>['dl_ok', 'dl_ok_2']),
      );
    });

    test('re-queues a task parked for Wi-Fi so it can start again', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          _taskJson(id: 'dl_wifi', status: 'waitingForWifi'),
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);

      final manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);

      // The point is that it is no longer parked: init re-queues it and pumps,
      // so it either starts, fails on the unreachable host, or parks again on
      // a real Wi-Fi check - never left sitting on the old status.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        manager.taskById('dl_wifi')?.status,
        isNot(DownloadStatus.waitingForWifi),
      );
    });


    test('a 416 retry keeps the claim and finishes instead of hanging',
        () async {
      final dir = await Directory.systemTemp.createTemp('snapmedia_retry');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final savePath = '${dir.path}/clip.mp4';
      // A stale partial file is what makes the next request a 416.
      await File('$savePath.part').writeAsBytes(List<int>.filled(8, 1));

      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          {
            ..._taskJson(id: 'dl_retry', status: 'paused'),
            'savePath': savePath,
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);

      final adapter = _RetryAfter416Adapter();
      final manager = DownloadManagerService(
        settingsService: settings,
        dio: Dio(BaseOptions())..httpClientAdapter = adapter,
      );
      await manager.init(prefs);
      await manager.resumeTask('dl_retry');

      for (var i = 0; i < 100; i++) {
        final status = manager.taskById('dl_retry')?.status;
        if (status == DownloadStatus.completed ||
            status == DownloadStatus.failed) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final task = manager.taskById('dl_retry')!;
      expect(adapter.calls, greaterThanOrEqualTo(2));
      expect(task.status, DownloadStatus.completed);
      expect(await File(savePath).exists(), isTrue);
      // The claim was released, so the slot is free again.
      expect(manager.activeQueueTasks, isEmpty);
    });


    test('a resume in the same tick as a pause still starts the download',
        () async {
      final dir = await Directory.systemTemp.createTemp('snapmedia_same_tick');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final savePath = '${dir.path}/clip.mp4';

      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          {
            ..._taskJson(id: 'dl_tick', status: 'paused'),
            'savePath': savePath,
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);

      final adapter = _ControlledAdapter();
      final manager = DownloadManagerService(
        settingsService: settings,
        dio: Dio(BaseOptions())..httpClientAdapter = adapter,
      );
      await manager.init(prefs);

      // Start it and let the transfer hang on the first body stream.
      await manager.resumeTask('dl_tick');
      for (var i = 0; i < 200 && adapter.controllers.isEmpty; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(adapter.controllers, hasLength(1));

      // The user gesture: tap pause, then tap play, without waiting in between.
      final paused = manager.pauseTask('dl_tick');
      final resumed = manager.resumeTask('dl_tick');
      await Future.wait([paused, resumed]);

      // The resume must not be swallowed while the paused transfer unwinds.
      for (var i = 0; i < 400 && adapter.controllers.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(adapter.controllers, hasLength(2));

      adapter.controllers.last.add(Uint8List.fromList(List<int>.filled(32, 7)));
      await adapter.controllers.last.close();

      for (var i = 0; i < 400; i++) {
        final status = manager.taskById('dl_tick')?.status;
        if (status == DownloadStatus.completed ||
            status == DownloadStatus.failed) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      expect(manager.taskById('dl_tick')?.status, DownloadStatus.completed);
      expect(manager.activeQueueTasks, isEmpty);
    });

    test('keeps only the newest completed downloads in the saved list',
        () async {
      final tasks = [
        for (var i = 0; i < 60; i++)
          _taskJson(
            id: 'dl_$i',
            status: 'completed',
            createdAt: '2026-12-01T10:${i.toString().padLeft(2, '0')}:00.000Z',
          ),
      ];
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode(tasks),
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);

      final manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);

      expect(manager.completedTasks, hasLength(50));
      expect(manager.completedTasks.last.id, 'dl_59');
      expect(manager.completedTasks.first.id, 'dl_10');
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

    test('an image download saves with an image extension', () async {
      // path_provider has no platform implementation under flutter test.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => Directory.systemTemp.path,
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);
      final manager = DownloadManagerService(settingsService: settings);
      await manager.init(prefs);

      final task = await manager.enqueueDirect(
        title: 'A photo post',
        url: 'https://example.invalid/photo.jpg',
        // The site calls it a video container; the kind says photo.
        container: 'mp4',
        isAudio: false,
        isImage: true,
        sizeBytes: 12345,
        sourceName: 'example.test',
        headers: const {},
      );

      expect(task.isImage, isTrue);
      expect(task.container, 'jpg');
      expect(task.savePath.endsWith('.jpg'), isTrue);
      expect(task.formatLabel, 'photo');
    });
  });


  group('Range handling', () {
    test('a URL that names its own range is never resumed', () {
      // A YouTube video-only URL serves exactly the range in its query; a
      // Range header on top of that earns a 403 from googlevideo.
      expect(
        DownloadManagerService.hasFixedRangeForTesting(
          'https://rr3.googlevideo.com/videoplayback?expire=1&range=0-913841&mime=video%2Fmp4',
        ),
        isTrue,
      );
      expect(
        DownloadManagerService.hasFixedRangeForTesting(
          'https://example.invalid/clip.mp4?token=abc',
        ),
        isFalse,
      );
      expect(
        DownloadManagerService.hasFixedRangeForTesting(
          'https://example.invalid/clip.mp4',
        ),
        isFalse,
      );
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
          MediaFormatOption(
            id: 'bbb_extract_m4a',
            label: 'Extract Audio (M4A)',
            container: 'm4a',
            isAudio: true,
            requiresAudioExtraction: true,
            url: 'https://example.test/bbb.mp4',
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
          supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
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
