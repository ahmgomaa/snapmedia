import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/models/download_task.dart';
import 'package:snapmedia/services/saved_file_service.dart';

/// A download the engine published through MediaStore has no path Dart can
/// open: the bytes and the shareable path both come from the platform.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(SavedFileService.channelName);
  late List<MethodCall> calls;
  late SavedFileService service;

  DownloadTask task({String savedUri = '', String savePath = ''}) {
    return DownloadTask(
      id: 'dl_1',
      mediaTitle: 'A clip',
      thumbnailUrl: '',
      sourceName: 'example.test',
      formatLabel: '720p MP4',
      container: 'mp4',
      isAudio: false,
      requiresAudioExtraction: false,
      url: 'https://example.invalid/clip.mp4',
      savePath: savePath,
      savedUri: savedUri,
      status: DownloadStatus.completed,
      createdAt: DateTime.utc(2026, 12, 11),
    );
  }

  setUp(() {
    calls = [];
    service = SavedFileService();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'readBytes') {
        return Uint8List.fromList(<int>[1, 2, 3]);
      }
      if (call.method == 'cachePath') return '/data/cache/shared/copy.mp4';
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });

  test('a MediaStore entry is read through the platform', () async {
    final bytes = await service.readBytes(
      task(savedUri: 'content://media/external/video/media/42'),
    );

    expect(bytes, <int>[1, 2, 3]);
    expect(calls.single.method, 'readBytes');
    expect(calls.single.arguments['uri'], 'content://media/external/video/media/42');
  });

  test('the share sheet gets a real path, not a content uri', () async {
    final path = await service.shareablePath(
      task(savedUri: 'content://media/external/video/media/42'),
    );

    expect(path, '/data/cache/shared/copy.mp4');
    expect(calls.single.method, 'cachePath');
    expect(calls.single.arguments['extension'], 'mp4');
  });

  test('a plain path never reaches the platform', () async {
    final path = await service.shareablePath(
      task(savePath: '/storage/emulated/0/Download/SnapMedia/clip.mp4'),
    );

    expect(path, '/storage/emulated/0/Download/SnapMedia/clip.mp4');
    expect(calls, isEmpty);
  });

  test('a download with no location at all reports nothing', () async {
    expect(await service.shareablePath(task()), isNull);
    expect(await service.readBytes(task()), isNull);
    expect(calls, isEmpty);
  });

  test('the model opens what the engine published', () {
    final published = task(
      savedUri: 'content://media/external/video/media/42',
      savePath: 'clip.mp4',
    );
    expect(published.location, 'content://media/external/video/media/42');
    expect(published.isContentUri, isTrue);

    final plain = task(savePath: '/storage/emulated/0/Download/clip.mp4');
    expect(plain.location, '/storage/emulated/0/Download/clip.mp4');
    expect(plain.isContentUri, isFalse);

    // It survives a round trip through storage, which is how a restart reads
    // the finished list back.
    final restored = DownloadTask.fromJson(published.toJson());
    expect(restored.savedUri, 'content://media/external/video/media/42');
    expect(restored.location, published.location);
  });
}
