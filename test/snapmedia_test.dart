import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/open_media_api_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';

void main() {
  group('OpenMediaApiService parsers', () {
    test('parses Archive.org metadata with string numbers and subdirs', () {
      final doc = OpenMediaApiService.parseArchiveSearchDoc({
        'identifier': 'BigBuckBunny_124',
        'title': ['Big Buck Bunny'],
        'creator': 'Blender Foundation',
        'mediatype': 'movies',
      });
      expect(doc, isNotNull);
      expect(doc!.id, 'BigBuckBunny_124');
      expect(doc.title, 'Big Buck Bunny');
      expect(
        doc.thumbnailUrl,
        'https://archive.org/services/img/BigBuckBunny_124',
      );

      final files = [
        {
          'name': 'Content/big_buck_bunny_720p_surround.mp4',
          'format': 'h.264',
          'size': '61878609',
          'height': '360',
          'width': '640',
          'length': '596.5',
        },
        {
          'name': 'Content/big_buck_bunny_720p_surround.ogv',
          'format': 'Ogg Video',
          'size': '46935223',
          'height': '300',
          'length': '596.48',
        },
        {
          'name': 'BigBuckBunny_124_meta.xml',
          'format': 'Metadata',
          'size': '1024',
        },
      ];

      final formats = OpenMediaApiService.parseArchiveMetadataFiles(
        'BigBuckBunny_124',
        files,
      );
      final duration = OpenMediaApiService.extractArchiveDurationSeconds(files);

      expect(duration, 597);
      expect(formats.length, 3);
      expect(formats.first.requiresAudioExtraction, isTrue);
      expect(formats.first.container, 'm4a');
      expect(
        formats[1].url,
        'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4',
      );
      expect(formats[1].sizeBytes, 61878609);
      expect(formats[1].isAudio, isFalse);
    });

    test('parses Wikimedia Commons query response', () {
      final items = OpenMediaApiService.parseWikimediaResponse({
        'query': {
          'pages': {
            '176224114': {
              'title': 'File:Nature_montage.webm',
              'imageinfo': [
                {
                  'url':
                      'https://upload.wikimedia.org/wikipedia/commons/4/49/Nature_montage.webm',
                  'thumburl':
                      'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/49/Nature_montage.webm/500px.jpg',
                  'mime': 'video/webm',
                  'size': 64378209,
                  'width': 1920,
                  'height': 1080,
                },
              ],
            },
          },
        },
      });

      expect(items, hasLength(1));
      expect(items.first.title, 'Nature montage');
      expect(items.first.sourceName, 'Wikimedia');
      expect(items.first.formats.first.container, 'webm');
      expect(items.first.formats.first.qualityBadge, 'HD');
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
            'sourceName': 'Archive.org',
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
            'sourceName': 'Wikimedia',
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
            sizeBytes: 61878609,
            qualityBadge: 'HD',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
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

      expect(find.text('Music & Audio'), findsOneWidget);
      expect(find.text('Video Resolution'), findsOneWidget);
      expect(find.text('Extract Audio (M4A)'), findsOneWidget);
      expect(find.text('720p Surround MP4'), findsOneWidget);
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
