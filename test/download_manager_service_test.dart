import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/failure_cause.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/audio_extractor_service.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

/// One canned HTTP answer, produced when the download makes its request.
typedef Responder = FutureOr<ResponseBody> Function(RequestOptions request);

/// Stands in for the network: answers with the queued responders in order and
/// records every request so the test can read the headers that went out.
class FakeHttpAdapter implements HttpClientAdapter {
  final List<Responder> _responders = [];
  final List<RequestOptions> requests = [];

  void respond(Responder responder) => _responders.add(responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (_responders.isEmpty) {
      throw StateError('Unexpected request to ${options.uri}');
    }
    return _responders.removeAt(0)(options);
  }

  @override
  void close({bool force = false}) {}
}

/// Writes a small placeholder file instead of running ffmpeg on the device.
class FakeAudioExtractor extends AudioExtractorService {
  FakeAudioExtractor({this.outputBytes = 3, this.failure});

  final int outputBytes;
  final Object? failure;
  final List<({String input, String output})> calls = [];

  @override
  Future<String> extractAudio({
    required String inputVideoPath,
    required String outputAudioPath,
  }) async {
    calls.add((input: inputVideoPath, output: outputAudioPath));
    if (failure != null) throw failure!;
    await File(outputAudioPath).writeAsBytes(List<int>.filled(outputBytes, 9));
    return outputAudioPath;
  }
}

ResponseBody body(int statusCode, List<int> bytes, {int? contentLength}) {
  return ResponseBody(
    Stream<Uint8List>.value(Uint8List.fromList(bytes)),
    statusCode,
    headers: {
      if (contentLength != null)
        'content-length': ['$contentLength']
      else
        'content-length': ['${bytes.length}'],
    },
  );
}

MediaItem mediaItem(String title) => MediaItem(
      id: 'item_${title.hashCode}',
      title: title,
      author: 'Somebody',
      thumbnailUrl: '',
      sourceName: 'Direct URL',
      pageUrl: 'https://example.invalid/watch',
    );

MediaFormatOption videoFormat({
  String label = '720p MP4',
  String container = 'MP4',
  int? sizeBytes = 10,
  bool isAudio = false,
  bool requiresAudioExtraction = false,
  Map<String, String> headers = const {'Referer': 'https://example.invalid/'},
}) {
  return MediaFormatOption(
    id: 'format_$label',
    label: label,
    container: container,
    isAudio: isAudio,
    requiresAudioExtraction: requiresAudioExtraction,
    url: 'https://example.invalid/media.mp4',
    sizeBytes: sizeBytes,
    qualityBadge: '720p',
    headers: headers,
  );
}

Future<void> settle([int rounds = 8]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> waitFor(
  bool Function() condition, {
  required String description,
}) async {
  for (var i = 0; i < 500; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for $description');
}

/// Bytes already written to [path], or 0 when the file is not there yet.
Future<int> lengthOf(String path) async {
  final file = File(path);
  return await file.exists() ? file.length() : 0;
}

/// Progress is only pushed to the task on a 450 ms tick, so the partial file on
/// disk is what tells the test how far a running download has got.
Future<void> waitForBytes(String path, int bytes) async {
  for (var i = 0; i < 500; i++) {
    if (await lengthOf(path) == bytes) return;
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for $path to reach $bytes bytes '
      '(it holds ${await lengthOf(path)})');
}

List<Map<String, dynamic>> savedTasks(SharedPreferences prefs) {
  final raw = prefs.getString('snapmedia_download_tasks');
  if (raw == null || raw.isEmpty) return const [];
  return (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late SharedPreferences prefs;
  late SettingsService settings;
  late FakeHttpAdapter adapter;
  late Dio dio;
  late FakeAudioExtractor extractor;

  void mockPlatformChannels({List<String> connectivity = const ['wifi']}) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => root.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => call.method == 'check' ? connectivity : null,
    );
  }

  /// Every manager this file builds, so tearDown can shut them all down. A
  /// manager left alive keeps a debounced save and a connectivity
  /// subscription; either can fire inside the next test and write this test's
  /// tasks into the next one's SharedPreferences.
  final List<DownloadManagerService> managers = [];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('snapmedia_downloads_');
    mockPlatformChannels();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = SettingsService();
    await settings.init(prefs);
    adapter = FakeHttpAdapter();
    dio = Dio()..httpClientAdapter = adapter;
    extractor = FakeAudioExtractor();
  });

  tearDown(() async {
    // Let the work this test scheduled (a queued pump, a debounced save)
    // finish while its own SharedPreferences are still in place; disposing
    // first would make a pump that is already in flight notify a dead
    // notifier.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (final manager in managers) {
      try {
        manager.dispose();
      } catch (_) {
        // a test that shuts its manager down itself disposes it here twice
      }
    }
    managers.clear();
    // Let a save that dispose flushed land before the next test replaces the
    // mock SharedPreferences.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      null,
    );
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  DownloadManagerService buildManager() {
    final manager = DownloadManagerService(
      settingsService: settings,
      audioExtractor: extractor,
      dio: dio,
    );
    managers.add(manager);
    return manager;
  }

  group('queue', () {
    test('runs one download at a time and keeps the rest queued', () async {
      await settings.setMaxConcurrentDownloads(1);
      final manager = buildManager();
      await manager.init(prefs);

      final firstStream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(firstStream.stream, 200, headers: {
            'content-length': ['8'],
          }));
      adapter.respond((_) => body(200, List<int>.filled(4, 2)));

      final first = await manager.enqueueDownload(
        item: mediaItem('First clip'),
        format: videoFormat(),
      );

      expect(first.status, DownloadStatus.queued);
      expect(first.container, 'mp4', reason: 'container is lower-cased');
      expect(first.formatLabel, '720p MP4');
      expect(first.totalBytes, 10);
      expect(first.isAudio, isFalse);
      expect(first.requiresAudioExtraction, isFalse);
      expect(first.url, 'https://example.invalid/media.mp4');
      expect(first.headers, {'Referer': 'https://example.invalid/'});
      expect(first.savePath, startsWith(root.path));
      expect(first.savePath, endsWith('.mp4'));

      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.downloading,
        description: 'the first download to start',
      );
      await waitFor(
        () => adapter.requests.isNotEmpty,
        description: 'the first request to go out',
      );

      final second = await manager.enqueueDownload(
        item: mediaItem('Second clip'),
        format: videoFormat(label: '360p MP4', container: 'MP4'),
      );
      // Give the queue pump every chance to (wrongly) start the second task.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(
        manager.allTasks.firstWhere((t) => t.id == second.id).status,
        DownloadStatus.queued,
        reason: 'only one slot is free and the first task holds it',
      );
      expect(adapter.requests, hasLength(1));

      final saved = savedTasks(prefs);
      expect(saved, hasLength(2));
      expect(saved.map((t) => t['id']), contains(first.id));
      expect(
        saved.firstWhere((t) => t['id'] == second.id)['status'],
        'queued',
      );

      firstStream.add(Uint8List.fromList(List<int>.filled(8, 1)));
      await firstStream.close();

      await waitFor(
        () => manager.completedTasks.length == 2,
        description: 'both downloads to finish',
      );
      expect(adapter.requests, hasLength(2));

      final finished = manager.allTasks.firstWhere((t) => t.id == first.id);
      expect(finished.status, DownloadStatus.completed);
      expect(finished.downloadedBytes, 8);
      expect(finished.totalBytes, 8);
      expect(finished.speedBytesPerSec, 0);
      expect(await File(finished.savePath).length(), 8);
      expect(await File('${finished.savePath}.part').exists(), isFalse);
    });

    test('sanitises the file name and drops a missing size', () async {
      await settings.setMaxConcurrentDownloads(1);
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      final task = await manager.enqueueDownload(
        item: mediaItem('a/b: c?'),
        format: videoFormat(sizeBytes: null),
      );
      await waitFor(
        () => task.status == DownloadStatus.completed ||
            manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );

      expect(task.savePath.split(Platform.pathSeparator).last,
          startsWith('a_b_ c_'));
      expect(task.totalBytes, 0, reason: 'no size was advertised');
    });
  });

  group('pause and resume', () {
    test('pauses a running download and keeps the partial file', () async {
      final manager = buildManager();
      await manager.init(prefs);

      final stream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(stream.stream, 200, headers: {
            'content-length': ['10'],
          }));

      final task = await manager.enqueueDownload(
        item: mediaItem('Paused clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.downloading,
        description: 'the download to start',
      );

      stream.add(Uint8List.fromList([1, 2, 3, 4]));
      await waitForBytes('${task.savePath}.part', 4);

      await manager.pauseTask(task.id);
      expect(manager.allTasks.first.status, DownloadStatus.paused);
      expect(manager.allTasks.first.speedBytesPerSec, 0);

      stream.add(Uint8List.fromList([5, 6, 7, 8, 9, 10]));
      await stream.close();
      await settle();

      final paused = manager.allTasks.first;
      expect(paused.status, DownloadStatus.paused,
          reason: 'late chunks must not resurrect a paused download');
      expect(await File('${paused.savePath}.part').length(), 4);
      expect(await File(paused.savePath).exists(), isFalse,
          reason: 'the partial file is not promoted to the final name');
      expect(savedTasks(prefs).single['status'], 'paused');
    });

    test('resumes from the partial file with a Range request', () async {
      final manager = buildManager();
      await manager.init(prefs);

      final firstStream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(firstStream.stream, 200, headers: {
            'content-length': ['10'],
          }));
      adapter.respond((_) => body(206, [5, 6, 7, 8, 9, 10], contentLength: 6));

      final task = await manager.enqueueDownload(
        item: mediaItem('Resumed clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.downloading,
        description: 'the download to start',
      );
      firstStream.add(Uint8List.fromList([1, 2, 3, 4]));
      await waitForBytes('${task.savePath}.part', 4);
      await manager.pauseTask(task.id);
      await firstStream.close();
      await settle();

      // A resume can land while the paused transfer is still unwinding; the
      // manager has to keep the task and start it, not swallow the resume.
      await manager.resumeTask(task.id);
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the resumed download to finish',
      );

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests[1].headers['Range'], 'bytes=4-');
      final done = manager.allTasks.first;
      expect(done.downloadedBytes, 10);
      expect(done.totalBytes, 10);
      expect(
        await File(done.savePath).readAsBytes(),
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
      );
      expect(await File('${done.savePath}.part').exists(), isFalse);
    });

    test('ignores resume for a finished task and for an unknown id', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      final task = await manager.enqueueDownload(
        item: mediaItem('Done clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );

      await manager.resumeTask(task.id);
      await manager.resumeTask('dl_missing');
      await settle();

      expect(manager.allTasks.first.status, DownloadStatus.completed);
      expect(adapter.requests, hasLength(1));
    });
  });

  group('range recovery', () {
    test('retries from zero after a 416 on the partial file', () async {
      await settings.setWifiOnly(true);
      mockPlatformChannels(connectivity: ['mobile']);
      final manager = buildManager();
      await manager.init(prefs);

      final task = await manager.enqueueDownload(
        item: mediaItem('Stale partial'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.waitingForWifi,
        description: 'the task to park on mobile data',
      );

      // A part file left over from an older run that the server no longer
      // accepts a range for.
      await File('${task.savePath}.part').writeAsBytes([1, 2, 3, 4]);

      adapter.respond((_) => body(416, const []));
      adapter.respond(
        (_) => body(200, [9, 9, 9, 9, 9, 9, 9, 9, 9, 9], contentLength: 10),
      );

      mockPlatformChannels(connectivity: ['wifi']);
      manager.resumeWaitingForWifiTasks();

      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the retry from zero to finish',
      );

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests[0].headers['Range'], 'bytes=4-');
      expect(adapter.requests[1].headers.containsKey('Range'), isFalse,
          reason: 'the part file is dropped before the retry');

      final done = manager.allTasks.first;
      expect(done.downloadedBytes, 10);
      expect(await File(done.savePath).readAsBytes(),
          List<int>.filled(10, 9));
      expect(await File('${done.savePath}.part').exists(), isFalse);
    });
  });

  group('wifi-only parking', () {
    test('parks on mobile data and starts when wifi comes back', () async {
      await settings.setWifiOnly(true);
      mockPlatformChannels(connectivity: ['mobile']);
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      final task = await manager.enqueueDownload(
        item: mediaItem('Parked clip'),
        format: videoFormat(),
      );
      await settle();

      expect(manager.allTasks.first.status, DownloadStatus.waitingForWifi);
      expect(manager.activeBadgeCount, 1);
      expect(adapter.requests, isEmpty);
      expect(savedTasks(prefs).single['status'], 'waitingForWifi');

      // Pausing a parked task takes it out of the wifi queue.
      await manager.pauseAll();
      expect(manager.allTasks.first.status, DownloadStatus.paused);
      await manager.resumeAll();
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.waitingForWifi,
        description: 'the resumed task to park again on mobile data',
      );

      // Still on mobile data: the task is parked again instead of downloading.
      manager.resumeWaitingForWifiTasks();
      await settle();
      expect(manager.allTasks.first.status, DownloadStatus.waitingForWifi);
      expect(adapter.requests, isEmpty);

      mockPlatformChannels(connectivity: ['wifi']);
      manager.resumeWaitingForWifiTasks();
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the parked download to finish',
      );
      expect(task.id, manager.allTasks.first.id);
      expect(adapter.requests, hasLength(1));
    });

    test('treats ethernet as an allowed network', () async {
      await settings.setWifiOnly(true);
      mockPlatformChannels(connectivity: ['ethernet']);
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      await manager.enqueueDownload(
        item: mediaItem('Wired clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to run over ethernet',
      );
      expect(adapter.requests, hasLength(1));
    });

    test('does not park when wifi-only is off', () async {
      mockPlatformChannels(connectivity: ['mobile']);
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      await manager.enqueueDownload(
        item: mediaItem('Mobile clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to run on mobile data',
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('cancel', () {
    test('drops a running task and deletes its partial file', () async {
      final manager = buildManager();
      await manager.init(prefs);

      final stream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(stream.stream, 200, headers: {
            'content-length': ['10'],
          }));

      final task = await manager.enqueueDownload(
        item: mediaItem('Canceled clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.downloading,
        description: 'the download to start',
      );
      stream.add(Uint8List.fromList([1, 2, 3, 4]));
      await waitForBytes('${task.savePath}.part', 4);

      await manager.cancelAndDeleteTask(task.id);
      stream.add(Uint8List.fromList([5, 6]));
      await stream.close();
      await settle();

      expect(manager.allTasks, isEmpty);
      expect(manager.activeQueueTasks, isEmpty);
      expect(await File('${task.savePath}.part').exists(), isFalse);
      expect(await File(task.savePath).exists(), isFalse);
      expect(savedTasks(prefs), isEmpty);
    });

    test('deletes the finished file of a completed task', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      final task = await manager.enqueueDownload(
        item: mediaItem('Delete me'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );
      expect(await File(task.savePath).exists(), isTrue);

      await manager.cancelAndDeleteTask(task.id);
      expect(await File(task.savePath).exists(), isFalse);
      expect(manager.completedTasks, isEmpty);
    });

    test('ignores an unknown task id', () async {
      final manager = buildManager();
      await manager.init(prefs);
      await manager.cancelAndDeleteTask('dl_missing');
      expect(manager.allTasks, isEmpty);
    });
  });

  group('restart recovery', () {
    Map<String, dynamic> storedTask(String id, String status) => {
          'id': id,
          'mediaTitle': 'Saved $id',
          'thumbnailUrl': '',
          'sourceName': 'Archive.org',
          'formatLabel': '720p MP4',
          'container': 'mp4',
          'isAudio': false,
          'requiresAudioExtraction': false,
          'url': 'https://example.invalid/$id.mp4',
          'savePath': '${root.path}/$id.mp4',
          'status': status,
          'headers': <String, String>{},
          'downloadedBytes': 1024,
          'totalBytes': 4096,
          'speedBytesPerSec': 512,
          'errorMessage': null,
          'createdAt': '2026-12-01T10:00:00.000Z',
        };

    test('parks interrupted work and keeps finished work', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          storedTask('dl_downloading', 'downloading'),
          storedTask('dl_queued', 'queued'),
          storedTask('dl_extracting', 'extractingAudio'),
          storedTask('dl_completed', 'completed'),
          storedTask('dl_canceled', 'canceled'),
          storedTask('dl_failed', 'failed'),
        ]),
      });
      prefs = await SharedPreferences.getInstance();
      settings = SettingsService();
      await settings.init(prefs);

      final manager = buildManager();
      await manager.init(prefs);

      final byId = {for (final t in manager.allTasks) t.id: t};
      // DownloadStatus has no canceled member any more, so a row written by an
      // older build comes back as paused instead of being dropped.
      expect(byId['dl_canceled']!.status, DownloadStatus.paused);
      for (final id in ['dl_downloading', 'dl_queued', 'dl_extracting']) {
        expect(byId[id]!.status, DownloadStatus.paused,
            reason: '$id was interrupted by the restart');
        expect(byId[id]!.speedBytesPerSec, 0);
      }
      expect(byId['dl_completed']!.status, DownloadStatus.completed);
      expect(byId['dl_failed']!.status, DownloadStatus.failed);
      expect(manager.activeBadgeCount, 0);
      expect(manager.completedTasks, hasLength(1));
      expect(manager.activeQueueTasks, hasLength(5));
      expect(adapter.requests, isEmpty,
          reason: 'restoring a queue must not start downloads by itself');
    });

    test('starts with an empty list when the stored JSON is broken', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': '{not json',
      });
      prefs = await SharedPreferences.getInstance();
      settings = SettingsService();
      await settings.init(prefs);

      final manager = buildManager();
      await manager.init(prefs);
      expect(manager.allTasks, isEmpty);
    });

    test('skips entries that are not objects', () async {
      SharedPreferences.setMockInitialValues({
        'snapmedia_download_tasks': jsonEncode([
          'garbage',
          42,
          storedTask('dl_ok', 'paused'),
        ]),
      });
      prefs = await SharedPreferences.getInstance();
      settings = SettingsService();
      await settings.init(prefs);

      final manager = buildManager();
      await manager.init(prefs);
      expect(manager.allTasks, hasLength(1));
      expect(manager.allTasks.single.id, 'dl_ok');
    });
  });

  group('direct urls', () {
    test('queues a direct url with the headers the site needs', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3, 4, 5]));
      adapter.respond((_) => body(200, [6, 7, 8]));

      final video = await manager.enqueueDirect(
        title: 'TikTok clip',
        url: 'https://example.invalid/v',
        container: '',
        isAudio: false,
        sizeBytes: 5,
        sourceName: 'TikTok',
        headers: const {'Referer': 'https://www.tiktok.com/'},
        thumbnailUrl: 'https://example.invalid/t.jpg',
      );

      expect(video.container, 'mp4', reason: 'an empty container means mp4');
      expect(video.formatLabel, 'video');
      expect(video.isAudio, isFalse);
      expect(video.requiresAudioExtraction, isFalse);
      expect(video.totalBytes, 5);
      expect(video.headers, {'Referer': 'https://www.tiktok.com/'});
      expect(video.thumbnailUrl, 'https://example.invalid/t.jpg');
      expect(video.savePath, endsWith('.mp4'));

      final audio = await manager.enqueueDirect(
        title: 'Audio only',
        url: 'https://example.invalid/a',
        container: 'M4A',
        isAudio: true,
        sizeBytes: 3,
        sourceName: 'TikTok',
        headers: const {},
      );

      expect(audio.container, 'm4a');
      expect(audio.formatLabel, 'audio');
      expect(audio.isAudio, isTrue);

      await waitFor(
        () => manager.completedTasks.length == 2,
        description: 'both direct downloads to finish',
      );
      expect(await File(video.savePath).length(), 5);
      expect(await File(audio.savePath).length(), 3);
    });
  });

  group('transfer limits', () {
    test('holds the transfer back to the configured speed limit', () async {
      await settings.setSpeedLimitKbps(1);
      final manager = buildManager();
      await manager.init(prefs);

      final stream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(stream.stream, 200, headers: {
            'content-length': ['512'],
          }));

      final task = await manager.enqueueDownload(
        item: mediaItem('Slow clip'),
        format: videoFormat(sizeBytes: 512),
      );
      await waitFor(
        () => adapter.requests.isNotEmpty,
        description: 'the request to go out',
      );

      final watch = Stopwatch()..start();
      stream.add(Uint8List.fromList(List<int>.filled(512, 1)));
      await waitForBytes('${task.savePath}.part', 512);
      await stream.close();
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the throttled download to finish',
      );
      watch.stop();

      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(180),
          reason: '1 KB/s means a 512 byte chunk has to wait for its window');
      expect(await File(task.savePath).length(), 512,
          reason: 'throttling must not drop bytes');
    });

    test('publishes progress and speed while the transfer runs', () async {
      final manager = buildManager();
      await manager.init(prefs);

      final stream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(stream.stream, 200, headers: {
            'content-length': ['8'],
          }));

      final task = await manager.enqueueDownload(
        item: mediaItem('Measured clip'),
        format: videoFormat(sizeBytes: 8),
      );
      await waitFor(
        () => adapter.requests.isNotEmpty,
        description: 'the request to go out',
      );

      stream.add(Uint8List.fromList([1, 2, 3, 4]));
      await waitForBytes('${task.savePath}.part', 4);
      await Future<void>.delayed(const Duration(milliseconds: 500));

      // The next chunk crosses the 450 ms UI tick, which publishes the numbers.
      stream.add(Uint8List.fromList([5, 6, 7, 8]));
      await waitForBytes('${task.savePath}.part', 8);
      await waitFor(
        () => manager.allTasks.first.downloadedBytes == 8,
        description: 'the progress tick to publish the bytes',
      );
      expect(manager.allTasks.first.speedBytesPerSec, greaterThan(0));

      await stream.close();
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );
      expect(manager.allTasks.first.speedBytesPerSec, 0,
          reason: 'the speed falls back to zero once the transfer is done');
      expect(task.id, manager.allTasks.first.id);
    });
  });

  group('failures', () {
    test('marks a network failure and retries it on resumeAll', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond(
        (request) => throw DioException.connectionError(
          requestOptions: request,
          reason: 'no route to host',
        ),
      );
      adapter.respond((_) => body(200, [1, 2, 3]));

      final task = await manager.enqueueDownload(
        item: mediaItem('Flaky clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.failed,
        description: 'the download to fail',
      );
      expect(manager.allTasks.first.errorMessage, isNotEmpty);
      expect(manager.allTasks.first.speedBytesPerSec, 0);
      expect(
        manager.allTasks.first.failureCause,
        FailureCause.network,
        reason: 'a connection error is the network, not an unknown failure',
      );
      expect(savedTasks(prefs).single['status'], 'failed');
      expect(savedTasks(prefs).single['failureCause'], 'network');

      await manager.resumeAll();
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the retried download to finish',
      );
      expect(manager.allTasks.first.errorMessage, isNull);
      expect(adapter.requests, hasLength(2));
      expect(task.id, manager.allTasks.first.id);
    });

    test('a dead media link is reported as an expired link', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond(
        (request) => throw DioException(
          requestOptions: request,
          type: DioExceptionType.badResponse,
          response: Response<void>(requestOptions: request, statusCode: 410),
        ),
      );

      await manager.enqueueDownload(
        item: mediaItem('Gone clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.failed,
        description: 'the download to fail',
      );

      // The handler that catches a rejected status has to classify it, or the
      // card falls back to the generic sentence instead of asking for a fresh
      // link.
      expect(manager.allTasks.first.failureCause, FailureCause.linkExpired);
      expect(savedTasks(prefs).single['failureCause'], 'linkExpired');
    });

    test('a 403 and a 404 are expired links too', () async {
      for (final status in [403, 404]) {
        final manager = buildManager();
        await manager.init(prefs);
        adapter.respond(
          (request) => throw DioException(
            requestOptions: request,
            type: DioExceptionType.badResponse,
            response:
                Response<void>(requestOptions: request, statusCode: status),
          ),
        );

        await manager.enqueueDownload(
          item: mediaItem('Refused clip $status'),
          format: videoFormat(),
        );
        await waitFor(
          () => manager.allTasks.first.status == DownloadStatus.failed,
          description: 'the $status download to fail',
        );
        expect(
          manager.allTasks.first.failureCause,
          FailureCause.linkExpired,
          reason: 'status $status',
        );
        manager.dispose();
        managers.remove(manager);
      }
    });

    test('pauses everything that is waiting', () async {
      await settings.setMaxConcurrentDownloads(1);
      final manager = buildManager();
      await manager.init(prefs);

      final stream = StreamController<Uint8List>();
      adapter.respond((_) => ResponseBody(stream.stream, 200, headers: {
            'content-length': ['10'],
          }));

      final running = await manager.enqueueDownload(
        item: mediaItem('Running clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.downloading,
        description: 'the download to start',
      );
      final queued = await manager.enqueueDownload(
        item: mediaItem('Queued clip'),
        format: videoFormat(),
      );
      await settle();

      await manager.pauseAll();
      stream.add(Uint8List.fromList([1, 2, 3, 4]));
      await stream.close();
      await settle();

      final byId = {for (final t in manager.allTasks) t.id: t};
      expect(byId[running.id]!.status, DownloadStatus.paused);
      expect(byId[queued.id]!.status, DownloadStatus.paused);
      expect(manager.activeBadgeCount, 0);
      expect(adapter.requests, hasLength(1));
    });
  });

  group('audio extraction', () {
    test('downloads the source, extracts the audio and finishes', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

      final task = await manager.enqueueDownload(
        item: mediaItem('Extract me'),
        format: videoFormat(
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
        ),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the extraction to finish',
      );

      expect(extractor.calls, hasLength(1));
      expect(extractor.calls.single.input, '${task.savePath}.source.mp4');
      expect(extractor.calls.single.output, task.savePath);
      expect(await File('${task.savePath}.source.mp4').exists(), isFalse,
          reason: 'the intermediate video is deleted after extraction');
      expect(await File('${task.savePath}.source.mp4.part').exists(), isFalse);

      final done = manager.allTasks.first;
      expect(done.status, DownloadStatus.completed);
      expect(done.downloadedBytes, 3, reason: 'size of the extracted audio');
      expect(done.totalBytes, 3);
      expect(await File(task.savePath).length(), 3);
    });

    test('replaces a stale intermediate video before extracting', () async {
      await settings.setWifiOnly(true);
      mockPlatformChannels(connectivity: ['mobile']);
      final manager = buildManager();
      await manager.init(prefs);

      final task = await manager.enqueueDownload(
        item: mediaItem('Leftover source'),
        format: videoFormat(
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
        ),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.waitingForWifi,
        description: 'the task to park',
      );

      // A source video left behind by an older, interrupted attempt.
      final stale = File('${task.savePath}.source.mp4');
      await stale.writeAsBytes(List<int>.filled(64, 7));

      adapter.respond((_) => body(200, [1, 2, 3, 4]));
      mockPlatformChannels(connectivity: ['wifi']);
      manager.resumeWaitingForWifiTasks();

      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the extraction to finish',
      );
      expect(await stale.exists(), isFalse,
          reason: 'the stale source is replaced by the fresh download');
      expect(await File(task.savePath).length(), 3);
      expect(extractor.calls, hasLength(1));
      expect(extractor.calls.single.input, stale.path);
    });

    test('fails the task when the extractor throws', () async {
      extractor = FakeAudioExtractor(
        failure: PlatformException(code: 'FFMPEG', message: 'decode failed'),
      );
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      await manager.enqueueDownload(
        item: mediaItem('Broken audio'),
        format: videoFormat(
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
        ),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.failed,
        description: 'the extraction failure to land',
      );
      expect(manager.allTasks.first.errorMessage, contains('decode failed'));
      expect(manager.allTasks.first.speedBytesPerSec, 0);
    });
  });

  group('lifecycle', () {
    test('shuts down cleanly when nothing is in flight', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3]));

      await manager.enqueueDownload(
        item: mediaItem('Finished clip'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );

      manager.dispose();
      expect(manager.completedTasks, hasLength(1));
    });
  });

  group('storage stats', () {
    test('counts only finished files and reads their size from disk', () async {
      final manager = buildManager();
      await manager.init(prefs);
      adapter.respond((_) => body(200, [1, 2, 3, 4]));

      final done = await manager.enqueueDownload(
        item: mediaItem('Counted'),
        format: videoFormat(),
      );
      await waitFor(
        () => manager.allTasks.first.status == DownloadStatus.completed,
        description: 'the download to finish',
      );

      // The file on disk is the source of truth for the size.
      await File(done.savePath).writeAsBytes(List<int>.filled(6, 1));

      final stats = await manager.computeStorageStats();
      expect(stats.totalCount, 1);
      expect(stats.totalBytes, 6);
    });

    test('reports nothing when no download has finished', () async {
      await settings.setWifiOnly(true);
      mockPlatformChannels(connectivity: ['mobile']);
      final manager = buildManager();
      await manager.init(prefs);
      await manager.enqueueDownload(
        item: mediaItem('Parked'),
        format: videoFormat(),
      );

      final stats = await manager.computeStorageStats();
      expect(stats.totalCount, 0);
      expect(stats.totalBytes, 0);
    });
  });
}
