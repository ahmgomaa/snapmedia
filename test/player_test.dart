import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import 'package:snapmedia/l10n/l10n.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/screens/full_player_screen.dart';
import 'package:snapmedia/services/playback_notification_service.dart';
import 'package:snapmedia/services/playback_position_store.dart';
import 'package:snapmedia/services/player_controller_service.dart';
import 'package:snapmedia/widgets/playback_seek_bar.dart';

DownloadTask _task({
  required String id,
  required String path,
  DownloadStatus status = DownloadStatus.completed,
  bool isAudio = false,
  String? title,
  int totalBytes = 1024,
  int downloadedBytes = 1024,
}) {
  return DownloadTask(
    id: id,
    mediaTitle: title ?? 'Clip $id',
    thumbnailUrl: '',
    sourceName: 'Archive.org',
    formatLabel: isAudio ? 'M4A' : '720p MP4',
    container: isAudio ? 'm4a' : 'mp4',
    isAudio: isAudio,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/$id',
    savePath: path,
    status: status,
    totalBytes: totalBytes,
    downloadedBytes: downloadedBytes,
    createdAt: DateTime.utc(2026, 12, 1),
  );
}

NowPlayingItem _nowPlaying(String path, {bool isAudio = false}) {
  return NowPlayingItem(
    id: 'dl_$path',
    title: 'Clip',
    subtitle: 'Offline',
    thumbnailUrl: '',
    sourceUrlOrPath: path,
    isLocalFile: true,
    isAudio: isAudio,
  );
}

void main() {
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('snapmedia_player_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  String writeFile(String name) {
    final file = File('${tempDir.path}/$name')..writeAsBytesSync([0, 1, 2, 3]);
    return file.path;
  }

  group('PlaybackPositionStore', () {
    test('keeps a position per file and reads it back', () async {
      final store = PlaybackPositionStore();
      await store.save(
        PlaybackPositionStore.keyForLocalFile('/movies/a.mp4'),
        position: const Duration(minutes: 1, seconds: 30),
        duration: const Duration(minutes: 10),
      );

      expect(
        store.positionFor(PlaybackPositionStore.keyForLocalFile('/movies/a.mp4')),
        const Duration(minutes: 1, seconds: 30),
      );
      expect(
        store.positionFor(PlaybackPositionStore.keyForLocalFile('/movies/b.mp4')),
        isNull,
      );
    });

    test('does not store the first few seconds of a file', () async {
      final store = PlaybackPositionStore();
      await store.save(
        'file:/movies/a.mp4',
        position: const Duration(seconds: 2),
        duration: const Duration(minutes: 10),
      );

      expect(store.positionFor('file:/movies/a.mp4'), isNull);
    });

    test('forgets a file that was played to the end', () async {
      final store = PlaybackPositionStore();
      await store.save(
        'file:/movies/a.mp4',
        position: const Duration(minutes: 9, seconds: 58),
        duration: const Duration(minutes: 10),
      );

      expect(store.positionFor('file:/movies/a.mp4'), isNull);
    });

    test('survives a new store over the same preferences', () async {
      final first = PlaybackPositionStore();
      await first.save(
        'file:/movies/a.mp4',
        position: const Duration(minutes: 4),
        duration: const Duration(minutes: 10),
      );

      final second = PlaybackPositionStore();
      await second.ensureLoaded();
      expect(second.positionFor('file:/movies/a.mp4'), const Duration(minutes: 4));
    });

    test('clear drops a single file', () async {
      final store = PlaybackPositionStore();
      await store.save(
        'file:/movies/a.mp4',
        position: const Duration(minutes: 4),
        duration: const Duration(minutes: 10),
      );
      await store.save(
        'file:/movies/b.mp4',
        position: const Duration(minutes: 2),
        duration: const Duration(minutes: 10),
      );

      await store.clear('file:/movies/a.mp4');

      expect(store.positionFor('file:/movies/a.mp4'), isNull);
      expect(store.positionFor('file:/movies/b.mp4'), const Duration(minutes: 2));
    });
  });

  group('PlayerControllerService', () {
    PlayerControllerService buildPlayer() => PlayerControllerService(
          observeLifecycle: false,
          usePlatformPlayer: false,
        );

    test('resumes a file where it stopped, and starts over at the end',
        () async {
      final path = writeFile('resume.mp4');
      final store = PlaybackPositionStore();
      await store.save(
        PlaybackPositionStore.keyForLocalFile(path),
        position: const Duration(minutes: 3),
        duration: const Duration(minutes: 10),
      );

      final player = PlayerControllerService(
        positionStore: store,
        observeLifecycle: false,
        usePlatformPlayer: false,
      );

      expect(
        await player.resumePointFor(
          _nowPlaying(path),
          const Duration(minutes: 10),
        ),
        const Duration(minutes: 3),
      );

      await store.save(
        PlaybackPositionStore.keyForLocalFile(path),
        position: const Duration(minutes: 9, seconds: 58),
        duration: const Duration(minutes: 10),
      );

      expect(
        await player.resumePointFor(
          _nowPlaying(path),
          const Duration(minutes: 10),
        ),
        Duration.zero,
      );
      expect(store.positionFor(PlaybackPositionStore.keyForLocalFile(path)),
          isNull);
    });

    test('saves the position while the file plays', () async {
      final path = writeFile('saves.mp4');
      final store = PlaybackPositionStore();
      final player = PlayerControllerService(
        positionStore: store,
        observeLifecycle: false,
        usePlatformPlayer: false,
      );

      await player.playDownloadedTask(_task(id: 'a', path: path));
      player.debugApplyValue(
        const VideoPlayerValue(
          duration: Duration(minutes: 10),
          position: Duration(minutes: 2),
          isPlaying: true,
        ),
      );
      await pumpEventQueue();

      expect(
        store.positionFor(PlaybackPositionStore.keyForLocalFile(path)),
        const Duration(minutes: 2),
      );
    });

    test('plays the next file in the queue when one ends', () async {
      final first = writeFile('one.mp4');
      final second = writeFile('two.mp4');
      final player = buildPlayer();

      await player.playDownloadedTask(
        _task(id: 'a', path: first),
        playlist: [
          _task(id: 'a', path: first),
          _task(id: 'b', path: second),
        ],
      );
      expect(player.currentIndex, 0);
      expect(player.hasNext, isTrue);

      player.debugApplyValue(
        const VideoPlayerValue(
          duration: Duration(minutes: 1),
          position: Duration(minutes: 1),
          isCompleted: true,
        ),
      );
      await pumpEventQueue();

      expect(player.currentIndex, 1);
      expect(player.currentItem?.downloadTask?.id, 'b');
      expect(player.hasNext, isFalse);
    });

    test('steps over a missing file instead of stopping on it', () async {
      final first = writeFile('one.mp4');
      final third = writeFile('three.mp4');
      final player = buildPlayer();

      await player.playDownloadedTask(
        _task(id: 'a', path: first),
        playlist: [
          _task(id: 'a', path: first),
          _task(id: 'gone', path: '${tempDir.path}/deleted.mp4'),
          _task(id: 'c', path: third),
        ],
      );

      player.debugApplyValue(
        const VideoPlayerValue(
          duration: Duration(minutes: 1),
          position: Duration(minutes: 1),
          isCompleted: true,
        ),
      );
      await pumpEventQueue();

      expect(player.currentIndex, 2);
      expect(player.currentItem?.downloadTask?.id, 'c');
    });

    test('says a file is missing instead of trying to decode it', () async {
      final player = buildPlayer();
      await player.playDownloadedTask(
        _task(id: 'gone', path: '${tempDir.path}/deleted.mp4'),
      );

      expect(player.failure, PlaybackFailure.missingFile);
      expect(player.errorMessage, contains('missing'));
      expect(player.isLoading, isFalse);
    });

    test('says a download is unfinished and how far along it is', () async {
      final player = buildPlayer();
      await player.playDownloadedTask(
        _task(
          id: 'busy',
          path: '${tempDir.path}/busy.mp4',
          status: DownloadStatus.downloading,
          totalBytes: 1000,
          downloadedBytes: 500,
        ),
      );

      expect(player.failure, PlaybackFailure.stillDownloading);
      expect(player.errorMessage, contains('50%'));
    });

    test('reports a failed download as failed, not as unfinished', () async {
      final player = buildPlayer();
      await player.playDownloadedTask(
        _task(
          id: 'bad',
          path: '${tempDir.path}/bad.mp4',
          status: DownloadStatus.failed,
        ),
      );

      expect(player.failure, PlaybackFailure.downloadFailed);
    });

    test('video pauses when the app leaves, audio does not', () async {
      final video = writeFile('video.mp4');
      final audio = writeFile('audio.m4a');
      final player = buildPlayer();

      await player.playDownloadedTask(_task(id: 'v', path: video));
      expect(player.pausesInBackground, isTrue);

      await player.playDownloadedTask(
        _task(id: 'a', path: audio, isAudio: true),
      );
      expect(player.pausesInBackground, isFalse);
    });

    test('drops one entry from the queue', () async {
      final a = writeFile('a.mp4');
      final b = writeFile('b.mp4');
      final c = writeFile('c.mp4');
      final player = buildPlayer();

      await player.playDownloadedTask(
        _task(id: 'a', path: a),
        playlist: [
          _task(id: 'a', path: a),
          _task(id: 'b', path: b),
          _task(id: 'c', path: c),
        ],
      );

      await player.removeFromQueue(1);
      await pumpEventQueue();

      expect(player.queue.map((i) => i.id).toList(), ['a', 'c']);
      expect(player.currentIndex, 0);
    });
  });

  group('PlaybackSeekBar', () {
    Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('shows the position and the duration', (tester) async {
      await tester.pumpWidget(
        wrap(
          PlaybackSeekBar(
            position: const Duration(minutes: 1, seconds: 5),
            duration: const Duration(minutes: 3),
            onSeek: (_) {},
          ),
        ),
      );

      expect(find.textContaining('01:05'), findsOneWidget);
      expect(find.textContaining('03:00'), findsOneWidget);
    });

    testWidgets('sends one seek when the drag ends, not one per tick',
        (tester) async {
      final seeks = <Duration>[];
      await tester.pumpWidget(
        wrap(
          PlaybackSeekBar(
            position: Duration.zero,
            duration: const Duration(minutes: 3),
            onSeek: seeks.add,
          ),
        ),
      );

      final slider = find.byKey(const Key('playback_seek_bar'));
      final gesture = await tester.startGesture(tester.getCenter(slider));

      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(18, 0));
        await tester.pump();
      }

      // Nothing is asked of the player while the finger is still down.
      expect(seeks, isEmpty);

      await gesture.up();
      await tester.pump();

      expect(seeks, hasLength(1));
      expect(seeks.single, greaterThan(Duration.zero));
    });

    testWidgets('the label follows the finger during the drag', (tester) async {
      await tester.pumpWidget(
        wrap(
          PlaybackSeekBar(
            position: Duration.zero,
            duration: const Duration(minutes: 3),
            onSeek: (_) {},
          ),
        ),
      );

      expect(find.textContaining('00:00'), findsOneWidget);

      final slider = find.byKey(const Key('playback_seek_bar'));
      final gesture = await tester.startGesture(tester.getCenter(slider));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();

      expect(find.textContaining('00:00'), findsNothing);

      await gesture.up();
      await tester.pump();
    });

    testWidgets('is not draggable before the duration is known',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          PlaybackSeekBar(
            position: Duration.zero,
            duration: Duration.zero,
            onSeek: (_) {},
          ),
        ),
      );

      final slider = tester.widget<Slider>(
        find.byKey(const Key('playback_seek_bar')),
      );
      expect(slider.onChanged, isNull);
    });
  });

  group('FullPlayerScreen', () {
    testWidgets('renders the current file, its queue and the speed control',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final first = writeFile('one.mp4');
      final second = writeFile('two.mp4');

      final player = PlayerControllerService(
        observeLifecycle: false,
        usePlatformPlayer: false,
      );
      addTearDown(player.dispose);

      await player.playDownloadedTask(
        _task(id: 'a', path: first, title: 'First clip'),
        playlist: [
          _task(id: 'a', path: first, title: 'First clip'),
          _task(id: 'b', path: second, title: 'Second clip'),
        ],
      );
      player.debugSetProgress(
        at: const Duration(seconds: 30),
        total: const Duration(minutes: 2),
        playing: true,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerControllerService>.value(
          value: player,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
            home: const FullPlayerScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('First clip'), findsWidgets);
      expect(find.text('Up next: Second clip'), findsOneWidget);
      expect(find.byKey(const Key('playback_seek_bar')), findsOneWidget);
      expect(find.textContaining('00:30'), findsOneWidget);
      expect(find.textContaining('02:00'), findsOneWidget);
      expect(find.byKey(const Key('playback_speed_menu')), findsOneWidget);
      expect(find.byTooltip('Queue'), findsOneWidget);
    });

    testWidgets('changes the playback speed from the menu', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final path = writeFile('one.mp4');
      final player = PlayerControllerService(
        observeLifecycle: false,
        usePlatformPlayer: false,
      );
      addTearDown(player.dispose);

      await player.playDownloadedTask(_task(id: 'a', path: path));
      player.debugSetProgress(
        at: const Duration(seconds: 10),
        total: const Duration(minutes: 2),
        playing: true,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerControllerService>.value(
          value: player,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
            home: const FullPlayerScreen(),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('playback_speed_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('1.5x').last);
      await tester.pumpAndSettle();

      expect(player.playbackSpeed, 1.5);
    });
  });

  group('PlaybackNotificationService', () {
    const channel = MethodChannel('snapmedia.test/playback');

    Future<List<String>> recordCalls({required bool granted}) async {
      final calls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'requestNotificationPermission') return granted;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      return calls;
    }

    Future<void> showOnce(PlaybackNotificationService service) {
      return service.show(
        title: 'Clip',
        subtitle: 'M4A • Offline',
        isPlaying: true,
        position: const Duration(seconds: 10),
        duration: const Duration(minutes: 2),
        canSkipNext: false,
        canSkipPrevious: false,
      );
    }

    testWidgets('asks for the notification permission once, then shows',
        (tester) async {
      final calls = await recordCalls(granted: true);
      final service = PlaybackNotificationService(
        channel: channel,
        supportedOverride: true,
      );

      await showOnce(service);
      await showOnce(service);

      expect(
        calls,
        ['requestNotificationPermission', 'show', 'show'],
      );
    });

    testWidgets('still shows the notification when the permission is refused',
        (tester) async {
      final calls = await recordCalls(granted: false);
      final service = PlaybackNotificationService(
        channel: channel,
        supportedOverride: true,
      );

      await showOnce(service);

      expect(calls, ['requestNotificationPermission', 'show']);
    });

    testWidgets('does nothing where the platform side is absent',
        (tester) async {
      final calls = await recordCalls(granted: true);
      final service = PlaybackNotificationService(
        channel: channel,
        supportedOverride: false,
      );

      await showOnce(service);

      expect(calls, isEmpty);
    });
  });

  group('app lifecycle', () {
    testWidgets('the player watches app lifecycle once a binding exists',
        (tester) async {
      final player = PlayerControllerService(usePlatformPlayer: false);
      expect(player.observesLifecycle, isTrue);
      player.dispose();
    });
  });
}
