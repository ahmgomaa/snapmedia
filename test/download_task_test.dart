import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/models/download_task.dart';

DownloadTask task({
  DownloadStatus status = DownloadStatus.downloading,
  int downloadedBytes = 0,
  int totalBytes = 0,
  String? errorMessage,
  Map<String, String> headers = const {},
}) {
  return DownloadTask(
    id: 'dl_1',
    mediaTitle: 'A clip',
    thumbnailUrl: 'https://example.invalid/t.jpg',
    sourceName: 'Archive.org',
    formatLabel: '720p MP4',
    container: 'mp4',
    isAudio: false,
    requiresAudioExtraction: false,
    url: 'https://example.invalid/v.mp4',
    savePath: '/downloads/a_clip.mp4',
    status: status,
    headers: headers,
    downloadedBytes: downloadedBytes,
    totalBytes: totalBytes,
    errorMessage: errorMessage,
    createdAt: DateTime.utc(2026, 12, 1, 10),
  );
}

void main() {
  group('progress', () {
    test('is the ratio of the bytes so far', () {
      expect(task(downloadedBytes: 256, totalBytes: 1024).progress, 0.25);
    });

    test('is complete for a finished task even without a size', () {
      expect(task(status: DownloadStatus.completed).progress, 1.0);
      expect(
        task(status: DownloadStatus.completed, downloadedBytes: 10).progress,
        1.0,
      );
    });

    test('stays at zero while the size is unknown', () {
      expect(task(downloadedBytes: 10, totalBytes: 0).progress, 0.0);
      expect(task(downloadedBytes: 10, totalBytes: -5).progress, 0.0);
    });

    test('clamps a download that overshoots its advertised size', () {
      expect(task(downloadedBytes: 2048, totalBytes: 1024).progress, 1.0);
    });

    test('clamps a negative byte count', () {
      expect(task(downloadedBytes: -10, totalBytes: 1024).progress, 0.0);
    });
  });

  group('copyWith', () {
    test('keeps the fields it was not given', () {
      final original = task(
        downloadedBytes: 10,
        totalBytes: 20,
        headers: const {'Referer': 'https://example.invalid/'},
      );
      final copy = original.copyWith(status: DownloadStatus.paused);

      expect(copy.id, original.id);
      expect(copy.mediaTitle, original.mediaTitle);
      expect(copy.headers, original.headers);
      expect(copy.downloadedBytes, 10);
      expect(copy.totalBytes, 20);
      expect(copy.status, DownloadStatus.paused);
    });

    test('clears an error only when asked', () {
      final failed = task(
        status: DownloadStatus.failed,
        errorMessage: 'no route to host',
      );

      expect(failed.copyWith(status: DownloadStatus.queued).errorMessage,
          'no route to host');
      expect(
        failed
            .copyWith(status: DownloadStatus.queued, clearErrorMessage: true)
            .errorMessage,
        isNull,
      );
    });

    test('replaces the request headers', () {
      final original = task(headers: const {'Referer': 'a'});
      final copy = original.copyWith(headers: const {'Referer': 'b'});

      expect(copy.headers, {'Referer': 'b'});
      expect(original.headers, {'Referer': 'a'});
    });
  });

  group('json', () {
    test('survives a round trip', () {
      final original = task(
        status: DownloadStatus.waitingForWifi,
        downloadedBytes: 512,
        totalBytes: 2048,
        headers: const {'Referer': 'https://example.invalid/', 'User-Agent': 'x'},
      );

      final restored = DownloadTask.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.mediaTitle, original.mediaTitle);
      expect(restored.thumbnailUrl, original.thumbnailUrl);
      expect(restored.sourceName, original.sourceName);
      expect(restored.formatLabel, original.formatLabel);
      expect(restored.container, original.container);
      expect(restored.isAudio, original.isAudio);
      expect(restored.requiresAudioExtraction, original.requiresAudioExtraction);
      expect(restored.url, original.url);
      expect(restored.savePath, original.savePath);
      expect(restored.status, DownloadStatus.waitingForWifi);
      expect(restored.headers, original.headers);
      expect(restored.downloadedBytes, 512);
      expect(restored.totalBytes, 2048);
      expect(restored.createdAt, original.createdAt);
    });

    test('writes the status by name', () {
      expect(task(status: DownloadStatus.extractingAudio).toJson()['status'],
          'extractingAudio');
    });

    test('parks a task whose stored status is unknown', () {
      final restored = DownloadTask.fromJson({
        'id': 'dl_old',
        'status': 'pausedForSomethingElse',
      });

      expect(restored.status, DownloadStatus.paused,
          reason: 'an unknown status must not start a download');
      expect(restored.id, 'dl_old');
    });

    test('fills in readable defaults for a sparse map', () {
      final restored = DownloadTask.fromJson({});

      expect(restored.mediaTitle, 'Untitled');
      expect(restored.sourceName, 'Open Media');
      expect(restored.formatLabel, 'MP4');
      expect(restored.container, 'mp4');
      expect(restored.isAudio, isFalse);
      expect(restored.requiresAudioExtraction, isFalse);
      expect(restored.headers, isEmpty);
      expect(restored.downloadedBytes, 0);
      expect(restored.totalBytes, 0);
      expect(restored.status, DownloadStatus.paused);
      expect(restored.createdAt, isA<DateTime>());
    });

    test('stringifies stored header values', () {
      final restored = DownloadTask.fromJson({
        'headers': {'Referer': 5, 9: 'nine'},
      });

      expect(restored.headers, {'Referer': '5', '9': 'nine'});
    });

  });
}
