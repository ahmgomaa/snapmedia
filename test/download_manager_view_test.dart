import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/models/failure_cause.dart';
import 'package:snapmedia/models/media_item.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

import 'support/fake_native_downloads.dart';

/// The manager is a view of the native queue: it shows what the engine
/// reports, decorates it from its own sidecar, and never invents a task.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNativeDownloads engine;
  late DownloadManagerService manager;
  late SettingsService settings;

  const videoFormat = MediaFormatOption(
    id: 'v720',
    label: '720p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/video.mp4',
    sizeBytes: 4096,
    height: 720,
    headers: {'Referer': 'https://example.invalid/'},
  );

  const audioFormat = MediaFormatOption(
    id: 'a128',
    label: 'Audio M4A',
    container: 'm4a',
    isAudio: true,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/audio.m4a',
    sizeBytes: 1024,
    headers: {'Referer': 'https://example.invalid/'},
  );

  const item = MediaItem(
    id: 'clip',
    title: 'A clip',
    author: 'Someone',
    thumbnailUrl: 'https://example.invalid/thumb.jpg',
    sourceName: 'example.test',
    pageUrl: 'https://example.invalid/page',
    formats: [videoFormat, audioFormat],
  );

  Future<void> start({
    Map<String, Object> prefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(Map<String, Object>.of(prefs));
    final shared = await SharedPreferences.getInstance();
    settings = SettingsService();
    await settings.init(shared);
    engine = FakeNativeDownloads();
    manager = DownloadManagerService(settingsService: settings, native: engine);
    await manager.init(shared);
  }

  test('renders the queue the engine reports, with speed and progress',
      () async {
    await start();
    engine.push(
      nativeTask(
        id: 'dl_a',
        title: 'Half done',
        state: 1,
        doneBytes: 512,
        totalBytes: 2048,
        bytesPerSecond: 1024,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final task = manager.taskById('dl_a')!;
    expect(task.status, DownloadStatus.downloading);
    expect(task.progress, closeTo(0.25, 0.001));
    expect(task.speedBytesPerSec, 1024);
    expect(task.mediaTitle, 'Half done');
    expect(manager.activeBadgeCount, 1);
  });

  test('maps every engine state onto a row', () async {
    await start();
    engine.push(nativeTask(id: 'dl_q', state: 0));
    engine.push(nativeTask(id: 'dl_run', state: 1));
    engine.push(nativeTask(id: 'dl_pause', state: 2));
    engine.push(nativeTask(id: 'dl_save', state: 3));
    engine.push(nativeTask(id: 'dl_done', state: 4, doneBytes: 100));
    engine.push(nativeTask(id: 'dl_fail', state: 5, errorMessage: 'no link'));
    engine.push(
      nativeTask(id: 'dl_wifi', state: 2, errorCode: 'waiting_wifi'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(manager.taskById('dl_q')!.status, DownloadStatus.queued);
    expect(manager.taskById('dl_run')!.status, DownloadStatus.downloading);
    expect(manager.taskById('dl_pause')!.status, DownloadStatus.paused);
    expect(
      manager.taskById('dl_save')!.status,
      DownloadStatus.extractingAudio,
    );
    expect(manager.taskById('dl_done')!.status, DownloadStatus.completed);
    expect(manager.taskById('dl_fail')!.status, DownloadStatus.failed);
    expect(manager.taskById('dl_fail')!.errorMessage, 'no link');
    // The engine parks a task it may not start on this network.
    expect(
      manager.taskById('dl_wifi')!.status,
      DownloadStatus.waitingForWifi,
    );
  });

  test('a failure keeps the engine sentence and a usable cause', () async {
    await start();
    engine.push(
      nativeTask(
        id: 'dl_refused',
        state: 5,
        errorCode: 'forbidden',
        errorMessage:
            'The download failed at segment 12 of 181: HTTP 403 from '
            'rr4---sn-abc.googlevideo.com. Open the page again and retry.',
      ),
    );
    engine.push(nativeTask(id: 'dl_space', state: 5, errorCode: 'no_space'));
    await Future<void>.delayed(Duration.zero);

    // The sentence the engine wrote is what the card shows, untouched.
    expect(
      manager.taskById('dl_refused')!.errorMessage,
      contains('segment 12 of 181: HTTP 403 from rr4---sn-abc.googlevideo.com'),
    );
    // A refusal is not a dead link: the fallback cause stays unknown.
    expect(manager.taskById('dl_refused')!.failureCause, FailureCause.unknown);
    expect(manager.taskById('dl_space')!.failureCause, FailureCause.noSpace);
  });

  test('a canceled task has no row', () async {
    await start();
    engine.push(nativeTask(id: 'dl_live', state: 1));
    engine.push(nativeTask(id: 'dl_gone', state: 6));
    await Future<void>.delayed(Duration.zero);

    expect(manager.taskById('dl_gone'), isNull);
    expect(manager.allTasks.map((t) => t.id), ['dl_live']);
  });

  test('a command names the task id and refreshes the queue', () async {
    await start();
    engine.push(nativeTask(id: 'dl_a', state: 1));
    await Future<void>.delayed(Duration.zero);

    await manager.pauseTask('dl_a');
    expect(engine.calls, contains('pause:dl_a'));
    expect(manager.taskById('dl_a')!.status, DownloadStatus.paused);

    await manager.resumeTask('dl_a');
    expect(engine.calls, contains('resume:dl_a'));
    expect(manager.taskById('dl_a')!.status, DownloadStatus.downloading);

    await manager.cancelAndDeleteTask('dl_a');
    expect(engine.calls, containsAllInOrder(['cancel:dl_a', 'remove:dl_a']));
    expect(manager.allTasks, isEmpty);
  });

  test('turning Wi-Fi-only off resumes only what the network parked',
      () async {
    await start();
    engine.push(
      nativeTask(id: 'dl_p', state: 2, errorCode: 'waiting_wifi'),
    );
    engine.push(nativeTask(id: 'dl_manual', state: 2));
    await Future<void>.delayed(Duration.zero);

    await manager.resumeWaitingForWifiTasks();

    expect(engine.calls, contains('resume:dl_p'));
    // A transfer the user paused by hand stays paused.
    expect(engine.calls, isNot(contains('resume:dl_manual')));
    expect(engine.calls, isNot(contains('resumeAll')));
    expect(manager.taskById('dl_p')!.status, DownloadStatus.downloading);
    expect(manager.taskById('dl_manual')!.status, DownloadStatus.paused);
  });

  test('pause all stops the queued tasks too, not just the running one',
      () async {
    await start();
    engine.push(nativeTask(id: 'dl_run', state: 1));
    engine.push(nativeTask(id: 'dl_next', state: 0));
    await Future<void>.delayed(Duration.zero);

    await manager.pauseAll();

    // Pausing only the running transfer would let the engine start the queued
    // one in the slot it freed.
    expect(engine.calls, containsAllInOrder(['pause:dl_run', 'pause:dl_next']));
    expect(manager.taskById('dl_run')!.status, DownloadStatus.paused);
    expect(manager.taskById('dl_next')!.status, DownloadStatus.paused);
  });

  test('enqueue sends the format and keeps the display data on this side',
      () async {
    await start();
    engine.push(nativeTask(id: 'dl_new', state: 0));

    await manager.enqueueDownload(item: item, format: videoFormat);

    final request = engine.enqueued.single;
    expect(request['url'], 'https://example.invalid/video.mp4');
    expect(request['pageUrl'], 'https://example.invalid/page');
    expect(request['title'], 'A clip');
    expect(request['extension'], 'mp4');
    expect(request['height'], 720);
    expect(request['sizeHint'], 4096);
    expect(request['origin'], 'example.test');
    expect(request['headers'], {'Referer': 'https://example.invalid/'});
    expect(request.containsKey('audioUrl'), isFalse);

    final task = manager.taskById('dl_new')!;
    expect(task.thumbnailUrl, 'https://example.invalid/thumb.jpg');
    expect(task.sourceName, 'example.test');
    expect(task.formatLabel, '720p MP4');
  });

  test('a paired download hands the engine both streams', () async {
    await start();
    engine.push(nativeTask(id: 'dl_new', state: 0));

    await manager.enqueueDownload(
      item: item,
      format: videoFormat,
      audio: audioFormat,
    );

    final request = engine.enqueued.single;
    expect(request['audioUrl'], 'https://example.invalid/audio.m4a');
    expect(request['audioMime'], 'audio/mp4');
    expect(request['audioExtension'], 'm4a');
    expect(request['audioHeaders'], {'Referer': 'https://example.invalid/'});
  });

  test('an image keeps an image extension whatever the site called it',
      () async {
    await start();
    engine.push(nativeTask(id: 'dl_new', state: 0));

    await manager.enqueueDirect(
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

    final request = engine.enqueued.single;
    expect(request['extension'], 'jpg');
    expect(request['kind'], 2);
    expect(request['mime'], 'image/jpeg');
    expect(manager.taskById('dl_new')!.isImage, isTrue);
  });

  test('a direct url carries the audio stream too', () async {
    await start();
    engine.push(nativeTask(id: 'dl_new', state: 0));

    await manager.enqueueDirect(
      title: 'A clip',
      url: 'https://example.invalid/video.mp4',
      container: 'mp4',
      isAudio: false,
      sizeBytes: 4096,
      sourceName: 'example.test',
      headers: const {'Referer': 'https://example.invalid/'},
      audioUrl: 'https://example.invalid/audio.m4a',
      audioHeaders: const {'Referer': 'https://example.invalid/'},
    );

    final request = engine.enqueued.single;
    expect(request['audioUrl'], 'https://example.invalid/audio.m4a');
    expect(request['audioExtension'], 'm4a');
    expect(request['audioHeaders'], {'Referer': 'https://example.invalid/'});
  });

  test('a refusal from the engine is raised, not swallowed', () async {
    await start();
    engine.nextId = '';
    engine.enqueueError = 'That audio stream cannot be joined to this video.';

    await expectLater(
      manager.enqueueDownload(item: item, format: videoFormat),
      throwsA(
        isA<DownloadRejected>().having(
          (e) => e.message,
          'message',
          'That audio stream cannot be joined to this video.',
        ),
      ),
    );
    expect(manager.allTasks, isEmpty);
  });

  test('the sidecar never resurrects a task the engine dropped', () async {
    // A sidecar entry from an earlier run whose task the engine no longer has.
    await start(
      prefs: {
        'snapmedia_task_meta':
            '{"dl_old":{"thumbnailUrl":"https://example.invalid/t.jpg",'
                '"sourceName":"example.test","formatLabel":"720p MP4",'
                '"isAudio":false,"isImage":false}}',
      },
    );

    expect(manager.taskById('dl_old'), isNull);
    expect(manager.allTasks, isEmpty);

    engine.push(nativeTask(id: 'dl_old', state: 1));
    await Future<void>.delayed(Duration.zero);
    // The engine reports it again, so the row is back with its decoration.
    expect(manager.taskById('dl_old')!.sourceName, isEmpty);
  });

  test('a task the engine drops is dropped from the sidecar', () async {
    await start();
    engine.push(nativeTask(id: 'dl_x', state: 1));
    await Future<void>.delayed(Duration.zero);
    await manager.enqueueDownload(item: item, format: videoFormat);
    engine.push(nativeTask(id: 'dl_new', state: 1));
    await Future<void>.delayed(Duration.zero);
    expect(manager.taskById('dl_new')!.sourceName, 'example.test');

    // The engine removes it; the decoration must go with it.
    await engine.remove('dl_new');
    await Future<void>.delayed(Duration.zero);
    expect(manager.taskById('dl_new'), isNull);
  });
}
