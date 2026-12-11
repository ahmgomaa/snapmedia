import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/extractor_service.dart';
import 'package:snapmedia/services/settings_service.dart';

import 'support/fake_native_downloads.dart';

/// A TikTok photo post is a photo, not a video with a broken player.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Image posts', () {
    test('an image format is mapped to an image, not a video', () {
      final format = ExtractorFormat.fromMap({
        'label': 'Photo',
        'url': 'https://example.invalid/photo.jpg',
        'container': 'jpg',
        'kind': 'image',
        'quality': '1080x1920',
        'sizeBytes': 12345,
        'headers': <String, String>{},
      });

      expect(format.isImage, isTrue);
      expect(format.isAudio, isFalse);
    });

    test('a video format keeps its height and its audio flag', () {
      final muxed = ExtractorFormat.fromMap({
        'label': '720p MP4',
        'url': 'https://example.invalid/720.mp4',
        'container': 'mp4',
        'kind': 'video',
        'height': 720,
        'hasAudio': true,
        'sizeBytes': 1000,
        'headers': <String, String>{},
      });
      final silent = ExtractorFormat.fromMap({
        'label': '1080p MP4',
        'url': 'https://example.invalid/1080.mp4',
        'container': 'mp4',
        'kind': 'video',
        'height': 1080,
        'hasAudio': false,
        'sizeBytes': 2000,
        'headers': <String, String>{},
      });

      expect(muxed.height, 720);
      expect(muxed.hasAudio, isTrue);
      expect(silent.height, 1080);
      expect(silent.hasAudio, isFalse);
    });

    test('an image download saves with an image extension', () async {
      // path_provider has no platform implementation under flutter test.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => Directory.systemTemp.path,
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);
      final engine = FakeNativeDownloads();
      final manager = DownloadManagerService(
        settingsService: settings,
        native: engine,
      );
      await manager.init(prefs);

      final task = await manager.enqueueDirect(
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

      expect(task.isImage, isTrue);
      expect(task.container, 'jpg');
      expect(task.formatLabel, 'photo');
      // The engine writes the file, so what matters here is that it was asked
      // for a .jpg and told this is an image.
      final request = engine.enqueued.single;
      expect(request['extension'], 'jpg');
      expect(request['mime'], 'image/jpeg');
      expect(request['kind'], 2);
    });
  });
}
