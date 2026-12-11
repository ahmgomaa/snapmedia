@Tags(['golden'])
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/l10n.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/screens/full_player_screen.dart';
import 'package:snapmedia/services/player_controller_service.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/queue_sheet.dart';

/// Screenshots of the player: part way through a file, the queue, and a file
/// that is not there any more. Rendered by the real widget tree at the same
/// phone size as the rest of the goldens.
///
/// Tagged `golden` like the others, so a plain `flutter test` skips them:
///
///   flutter test --tags golden --run-skipped                  # compare
///   flutter test --tags golden --run-skipped --update-goldens  # regenerate
void main() {
  const phone = Size(1080, 2400);
  const dpr = 2.625;

  // The player checks the file is really there before it opens it, so the
  // files behind a golden that shows playback have to exist on disk.
  late Directory files;

  setUp(() {
    files = Directory.systemTemp.createTempSync('snapmedia_player_golden');
  });

  tearDown(() {
    if (files.existsSync()) files.deleteSync(recursive: true);
  });

  String file(String name) {
    final handle = File('${files.path}/$name')..writeAsBytesSync([0, 1, 2]);
    return handle.path;
  }

  DownloadTask task(
    String id,
    String title,
    String path, {
    bool isAudio = true,
    DownloadStatus status = DownloadStatus.completed,
  }) {
    return DownloadTask(
      id: id,
      mediaTitle: title,
      thumbnailUrl: '',
      sourceName: 'Archive.org',
      formatLabel: isAudio ? 'M4A 128k' : '720p MP4',
      container: isAudio ? 'm4a' : 'mp4',
      isAudio: isAudio,
      requiresAudioExtraction: false,
      url: 'https://example.invalid/$id',
      savePath: path,
      status: status,
      totalBytes: 5 * 1024 * 1024,
      downloadedBytes: 5 * 1024 * 1024,
      createdAt: DateTime.utc(2026, 12, 11, 9),
    );
  }

  Future<PlayerControllerService> pumpPlayer(
    WidgetTester tester, {
    required DownloadTask current,
    required List<DownloadTask> queue,
  }) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});

    final player = PlayerControllerService(
      observeLifecycle: false,
      usePlatformPlayer: false,
    );
    addTearDown(player.dispose);

    await player.playDownloadedTask(current, playlist: queue);

    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerControllerService>.value(
        value: player,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.darkTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
          home: const FullPlayerScreen(),
        ),
      ),
    );
    await tester.pump();
    return player;
  }

  testWidgets('full player, part way through a file', (tester) async {
    final player = await pumpPlayer(
      tester,
      current: task('a', 'Big Buck Bunny (Blender Open Movie)', file('a.m4a')),
      queue: [
        task('a', 'Big Buck Bunny (Blender Open Movie)', file('a.m4a')),
        task('b', 'Nature Montage, ambient mix', file('b.m4a')),
        task('c', 'Cairo at dusk, timelapse', file('c.mp4'), isAudio: false),
      ],
    );
    player.debugSetProgress(
      at: const Duration(minutes: 1, seconds: 23),
      total: const Duration(minutes: 3, seconds: 45),
      playing: true,
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('full_player_dark.png'),
    );
  });

  testWidgets('queue sheet', (tester) async {
    final player = await pumpPlayer(
      tester,
      current: task('a', 'Big Buck Bunny (Blender Open Movie)', file('a.m4a')),
      queue: [
        task('a', 'Big Buck Bunny (Blender Open Movie)', file('a.m4a')),
        task('b', 'Nature Montage, ambient mix', file('b.m4a')),
        task('c', 'Cairo at dusk, timelapse', file('c.mp4'), isAudio: false),
      ],
    );
    player.debugSetProgress(
      at: const Duration(minutes: 1, seconds: 23),
      total: const Duration(minutes: 3, seconds: 45),
      playing: true,
    );
    await tester.pump();

    unawaited(QueueSheet.show(tester.element(find.byType(FullPlayerScreen))));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('queue_sheet_dark.png'),
    );
  });

  testWidgets('a file that is gone from the device', (tester) async {
    await pumpPlayer(
      tester,
      current: task('gone', 'Deleted clip', '${files.path}/gone.mp4', isAudio: false),
      queue: [
        task('gone', 'Deleted clip', '${files.path}/gone.mp4', isAudio: false),
        task('b', 'Nature Montage, ambient mix', file('b.m4a')),
      ],
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('player_missing_file_dark.png'),
    );
  });
}
