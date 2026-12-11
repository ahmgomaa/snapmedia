import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/widgets/format_picker_sheet.dart';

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
