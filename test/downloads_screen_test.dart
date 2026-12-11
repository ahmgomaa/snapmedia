import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/l10n.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/screens/downloads_screen.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/file_share.dart';
import 'package:snapmedia/widgets/file_sort.dart';

/// One finished download as it is stored on disk, so the screen sees exactly
/// what a restart would give it.
Map<String, Object?> storedTask({
  required String id,
  required String title,
  String container = 'mp4',
  bool isAudio = false,
  bool isImage = false,
  int bytes = 1048576,
  String source = 'Archive.org',
  String createdAt = '2026-12-11T09:12:00.000Z',
  String status = 'completed',
}) {
  return {
    'id': id,
    'mediaTitle': title,
    'thumbnailUrl': '',
    'sourceName': source,
    'formatLabel': '720p MP4',
    'container': container,
    'isAudio': isAudio,
    'isImage': isImage,
    'requiresAudioExtraction': false,
    'url': 'https://example.invalid/$id',
    'savePath': '/data/user/0/com.snapmedia.snapmedia/files/$id.$container',
    'status': status,
    'headers': <String, String>{},
    'downloadedBytes': bytes,
    'totalBytes': bytes,
    'speedBytesPerSec': 0,
    'errorMessage': null,
    'createdAt': createdAt,
  };
}

void main() {
  late DownloadManagerService manager;

  Future<void> pumpScreen(
    WidgetTester tester, {
    List<Map<String, Object?>> tasks = const [],
    Map<String, Object> prefs = const {},
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      ...prefs,
      if (tasks.isNotEmpty) 'snapmedia_download_tasks': jsonEncode(tasks),
    });
    late final SettingsService settings;
    // runAsync: a long saved list is decoded on a real isolate, and a real
    // Future never completes inside the test's fake clock.
    await tester.runAsync(() async {
      final shared = await SharedPreferences.getInstance();
      settings = SettingsService();
      await settings.init(shared);
      manager = DownloadManagerService(settingsService: settings);
      await manager.init(shared);
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsService>.value(value: settings),
          ChangeNotifierProvider<DownloadManagerService>.value(value: manager),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DownloadsScreen(onPlayTask: (_, _) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The screen opens on the queue; the library is the other tab.
    await tester.tap(find.textContaining('Downloaded ('));
    await tester.pumpAndSettle();
  }

  double topOf(WidgetTester tester, String title) =>
      tester.getTopLeft(find.text(title)).dy;

  List<Map<String, Object?>> threeFiles() => [
        storedTask(
          id: 'old',
          title: 'Ancient Documentary',
          bytes: 900000,
          createdAt: '2026-12-01T09:00:00.000Z',
        ),
        storedTask(
          id: 'new',
          title: 'Fresh Clip',
          bytes: 5000000,
          createdAt: '2026-12-11T09:00:00.000Z',
        ),
        storedTask(
          id: 'mid',
          title: 'Middle Track',
          container: 'm4a',
          isAudio: true,
          bytes: 2000000,
          createdAt: '2026-12-06T09:00:00.000Z',
        ),
      ];

  testWidgets('orders the library newest first by default', (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    expect(topOf(tester, 'Fresh Clip'), lessThan(topOf(tester, 'Middle Track')));
    expect(topOf(tester, 'Middle Track'), lessThan(topOf(tester, 'Ancient Documentary')));
  });

  testWidgets('restores the order that was chosen last time', (tester) async {
    await pumpScreen(
      tester,
      tasks: threeFiles(),
      prefs: {fileSortPrefsKey: 'size'},
    );

    expect(topOf(tester, 'Fresh Clip'), lessThan(topOf(tester, 'Middle Track')));
    expect(topOf(tester, 'Middle Track'), lessThan(topOf(tester, 'Ancient Documentary')));
  });

  testWidgets('sorting by name reorders the list and remembers the choice',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.tap(find.byTooltip('Sort by date added'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();

    expect(topOf(tester, 'Ancient Documentary'), lessThan(topOf(tester, 'Fresh Clip')));
    expect(topOf(tester, 'Fresh Clip'), lessThan(topOf(tester, 'Middle Track')));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(fileSortPrefsKey), 'name');
  });

  testWidgets('search narrows the library to matching files', (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.tap(find.byTooltip('Search downloaded files'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'track');
    await tester.pumpAndSettle();

    expect(find.text('Middle Track'), findsOneWidget);
    expect(find.text('Fresh Clip'), findsNothing);
    expect(find.text('1 file • 1.9 MB'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Clip'), findsOneWidget);
  });

  testWidgets('a search with no match says so instead of showing nothing',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.tap(find.byTooltip('Search downloaded files'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();

    expect(find.text('No files match "zzzz"'), findsOneWidget);
  });

  testWidgets('an empty library says what to do next', (tester) async {
    await pumpScreen(tester);
    expect(find.text('No files yet'), findsOneWidget);
  });

  testWidgets('type chips filter by the kind the model recorded',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Middle Track'), findsOneWidget);
    expect(find.text('Fresh Clip'), findsNothing);

    await tester.tap(find.text('Photos'));
    await tester.pumpAndSettle();
    expect(find.text('No Photos yet'), findsOneWidget);

    await tester.tap(find.text('Show every file'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Clip'), findsOneWidget);
  });

  testWidgets('a long press selects one file and the bar acts on the set',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.longPress(find.text('Fresh Clip'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('Middle Track'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Select every file in view'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Stop selecting'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsNothing);
  });

  testWidgets('delete takes the rows away and undo puts them back',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.longPress(find.text('Fresh Clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Fresh Clip'), findsNothing);
    expect(find.text('Deleted "Fresh Clip"'), findsOneWidget);
    // Nothing is gone from the app while the window is open.
    expect(manager.completedTasks.length, 3);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Fresh Clip'), findsOneWidget);
    expect(manager.completedTasks.length, 3);
  });

  testWidgets('delete removes the file once the undo window closes',
      (tester) async {
    await pumpScreen(tester, tasks: threeFiles());

    await tester.longPress(find.text('Fresh Clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(manager.completedTasks.length, 3);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(manager.completedTasks.length, 2);
    expect(find.text('Fresh Clip'), findsNothing);
  });

  test('a file is shared as what it actually is', () {
    DownloadTask make(String container, {bool isAudio = false, bool isImage = false}) {
      return DownloadTask.fromJson(storedTask(
        id: 'x',
        title: 'x',
        container: container,
        isAudio: isAudio,
        isImage: isImage,
      ));
    }

    expect(FileShare.mimeTypeFor(make('m4a', isAudio: true)), 'audio/mp4');
    expect(FileShare.mimeTypeFor(make('jpg', isImage: true)), 'image/jpeg');
    expect(FileShare.mimeTypeFor(make('mp4')), 'video/mp4');
    // An unknown container falls back to the kind, never to a wrong type.
    expect(FileShare.mimeTypeFor(make('m4a', isAudio: true)), 'audio/mp4');
    expect(FileShare.mimeTypeFor(make('weird', isAudio: true)), 'audio/*');
    expect(FileShare.mimeTypeFor(make('weird', isImage: true)), 'image/*');

    expect(
      FileShare.mimeTypeForAll([make('mp4'), make('mkv')]),
      'video/*',
    );
    expect(
      FileShare.mimeTypeForAll([make('mp4'), make('jpg', isImage: true)]),
      '*/*',
    );
  });
}
