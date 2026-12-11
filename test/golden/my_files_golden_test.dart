import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

import '../support/fake_native_downloads.dart';

/// The library tab at phone size, in the two states that carry the most
/// layout: a normal list, and a running selection with its action bar. Run
/// with `flutter test --update-goldens` to regenerate.
void main() {
  const phone = Size(1080, 2400);
  const dpr = 2.625;

  Map<String, Object?> file({
    required String id,
    required String title,
    required String container,
    bool isAudio = false,
    bool isImage = false,
    required int bytes,
    required String createdAt,
    String source = 'Archive.org',
  }) {
    return {
      'id': id,
      'mediaTitle': title,
      'thumbnailUrl': '',
      'sourceName': source,
      'formatLabel': '720p Surround MP4',
      'container': container,
      'isAudio': isAudio,
      'isImage': isImage,
      'requiresAudioExtraction': false,
      'url': 'https://example.invalid/$id',
      'savePath': '/storage/emulated/0/Download/$id.$container',
      'status': 'completed',
      'headers': <String, String>{},
      'downloadedBytes': bytes,
      'totalBytes': bytes,
      'speedBytesPerSec': 0,
      'errorMessage': null,
      'createdAt': createdAt,
    };
  }

  /// A library with one of everything, plus one download still in the queue so
  /// both tab counts are real numbers.
  List<Map<String, Object?>> seededFiles() => [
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
          file(
            id: 'dl_video',
            title: 'Big Buck Bunny (Blender Open Movie)',
            container: 'mp4',
            bytes: 61878609,
            createdAt: '2026-12-11T08:40:00.000Z',
          ),
          file(
            id: 'dl_track',
            title: 'Ambient Chill Acoustic Loop (Royalty Free)',
            container: 'm4a',
            isAudio: true,
            bytes: 4194304,
            createdAt: '2026-12-10T19:05:00.000Z',
          ),
          file(
            id: 'dl_photo',
            title: 'Nasa Earth At Night',
            container: 'jpg',
            isImage: true,
            bytes: 2334000,
            createdAt: '2026-12-09T14:22:00.000Z',
            source: 'Wikimedia Commons',
          ),
          file(
            id: 'dl_doc',
            title: 'Ocean Documentary Full Episode',
            container: 'webm',
            bytes: 128849018,
            createdAt: '2026-12-04T07:15:00.000Z',
          ),
          file(
            id: 'dl_drum',
            title: 'Drum And Bass Breakbeat Sample',
            container: 'mp3',
            isAudio: true,
            bytes: 9300000,
            createdAt: '2026-11-28T21:40:00.000Z',
          ),
      ];

  Future<void> pumpLibrary(WidgetTester tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    // The engine holds the queue; the sidecar holds what only the picker knew.
    final seeds = seededFiles().map(fromStoredTask).toList();
    final engine = FakeNativeDownloads(
      tasks: seeds.map((seed) => seed.task).toList(),
    );
    SharedPreferences.setMockInitialValues({
      'snapmedia_task_meta': jsonEncode({
        for (final seed in seeds) seed.task.id: seed.meta,
      }),
    });

    late final SettingsService settings;
    late final DownloadManagerService downloads;
    // runAsync: the manager decodes a long saved list on a real isolate, and a
    // real Future never completes inside the test's fake clock.
    await tester.runAsync(() async {
      final sharedPrefs = await SharedPreferences.getInstance();
      settings = SettingsService();
      await settings.init(sharedPrefs);
      downloads = DownloadManagerService(
        settingsService: settings,
        native: engine,
      );
      await downloads.init(sharedPrefs);
    });

    await tester.pumpWidget(
      SnapMediaApp(
        settingsService: settings,
        downloadManager: downloads,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Files'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Downloaded ('));
    await tester.pumpAndSettle();
  }

  testWidgets('my files, the library in its normal state', tags: 'golden', (tester) async {
    await pumpLibrary(tester);
    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('my_files_library_dark.png'),
    );
  });

  testWidgets('my files, a selection with the action bar', tags: 'golden', (tester) async {
    await pumpLibrary(tester);

    await tester.longPress(find.text('Big Buck Bunny (Blender Open Movie)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ambient Chill Acoustic Loop (Royalty Free)'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(SnapMediaApp),
      matchesGoldenFile('my_files_selection_dark.png'),
    );
  });
}
