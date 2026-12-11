import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/services/extractor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.snapmedia.app/extractor');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answerWith(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => handler(call),
    );
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('ExtractorService.resolve', () {
    test('sends the url and parses the map the native side returns', () async {
      MethodCall? seen;
      answerWith((call) {
        seen = call;
        return <String, dynamic>{
          'title': 'A clip',
          'author': 'someone',
          'thumbnailUrl': 'https://example.invalid/t.jpg',
          'site': 'YouTube',
          'logLine': 'youtube: 2 formats',
          'durationSeconds': 61,
          'formats': [
            {
              'label': '1080p MP4',
              'url': 'https://example.invalid/v.mp4',
              'container': 'mp4',
              'mime': 'video/mp4',
              'kind': 'video',
              'quality': '1080p',
              'sizeBytes': 2048,
              'headers': {'Referer': 'https://www.youtube.com/'},
            },
          ],
        };
      });

      final result = await ExtractorService().resolve('https://youtu.be/x');

      expect(seen?.method, 'resolve');
      expect(seen?.arguments, {'url': 'https://youtu.be/x'});
      expect(result.title, 'A clip');
      expect(result.site, 'YouTube');
      expect(result.durationSeconds, 61);
      expect(result.formats, hasLength(1));
      expect(result.formats.single.container, 'mp4');
      expect(result.formats.single.isAudio, isFalse);
      expect(result.formats.single.headers, {'Referer': 'https://www.youtube.com/'});
    });

    test('rejects an empty answer from the extractor', () async {
      answerWith((_) => null);

      await expectLater(
        ExtractorService().resolve('https://youtu.be/x'),
        throwsA(
          isA<ExtractorException>()
              .having((e) => e.message, 'message', 'Could not read that link.')
              .having((e) => e.code, 'code', isNull),
        ),
      );
    });

    test('rejects a result without a downloadable format', () async {
      answerWith((_) => <String, dynamic>{
            'title': 'A clip',
            'site': 'TikTok',
            'formats': <dynamic>[],
          });

      await expectLater(
        ExtractorService().resolve('https://www.tiktok.com/@a/video/1'),
        throwsA(
          isA<ExtractorException>().having(
            (e) => e.message,
            'message',
            'No downloadable format on that link.',
          ),
        ),
      );
    });

    test('rejects a result whose formats are not maps', () async {
      answerWith((_) => <String, dynamic>{
            'title': 'A clip',
            'formats': ['not a map', 7],
          });

      await expectLater(
        ExtractorService().resolve('https://x.com/a/status/1'),
        throwsA(isA<ExtractorException>()),
      );
    });

    test('passes the native message and code through', () async {
      answerWith((_) => throw PlatformException(
            code: 'NO_EXTRACTOR',
            message: 'That link is a playlist, not a single video.',
          ));

      await expectLater(
        ExtractorService().resolve('https://www.youtube.com/playlist?list=1'),
        throwsA(
          isA<ExtractorException>()
              .having((e) => e.message, 'message',
                  'That link is a playlist, not a single video.')
              .having((e) => e.code, 'code', 'NO_EXTRACTOR'),
        ),
      );
    });

    test('falls back to a readable message when the native one is blank',
        () async {
      for (final message in [null, '', '   ']) {
        answerWith((_) => throw PlatformException(
              code: 'FAILED',
              message: message,
            ));

        await expectLater(
          ExtractorService().resolve('https://x.com/a/status/1'),
          throwsA(
            isA<ExtractorException>()
                .having((e) => e.message, 'message', 'Could not read that link.')
                .having((e) => e.code, 'code', 'FAILED'),
          ),
        );
      }
    });

    test('reports a build without the extractor', () async {
      // No handler registered: the channel reports a missing plugin.
      await expectLater(
        ExtractorService().resolve('https://youtu.be/x'),
        throwsA(
          isA<ExtractorException>().having(
            (e) => e.message,
            'message',
            'The extractor is not available in this build.',
          ),
        ),
      );
    });

    test('renders as the plain message', () {
      const error = ExtractorException('Could not read that link.');
      expect(error.toString(), 'Could not read that link.');
    });
  });

  group('ExtractorFormat.fromMap', () {
    test('fills in defaults for a sparse map', () {
      final format = ExtractorFormat.fromMap({});

      expect(format.label, '');
      expect(format.url, '');
      expect(format.container, 'mp4');
      expect(format.isAudio, isFalse);
      expect(format.quality, '');
      expect(format.sizeBytes, 0);
      expect(format.headers, isEmpty);
    });

    test('reads the audio kind and stringifies headers', () {
      final format = ExtractorFormat.fromMap({
        'kind': 'audio',
        'headers': {'Referer': 42, 7: 'seven'},
      });

      expect(format.isAudio, isTrue);
      expect(format.headers, {'Referer': '42', '7': 'seven'});
    });

    test('ignores headers that are not a map and rounds numbers', () {
      final format = ExtractorFormat.fromMap({
        'kind': 'video',
        'headers': 'nope',
        'sizeBytes': 1024.6,
      });

      expect(format.isAudio, isFalse);
      expect(format.headers, isEmpty);
      expect(format.sizeBytes, 1024);
    });
  });

  group('ExtractorResult.fromMap', () {
    test('keeps only the entries that are maps', () {
      final result = ExtractorResult.fromMap({
        'formats': [
          {'url': 'https://example.invalid/a.mp4'},
          'garbage',
          null,
        ],
      });

      expect(result.formats, hasLength(1));
      expect(result.formats.single.url, 'https://example.invalid/a.mp4');
      expect(result.title, '');
      expect(result.durationSeconds, 0);
    });

    test('treats a missing format list as no formats', () {
      final result = ExtractorResult.fromMap({'title': 'Only a title'});
      expect(result.formats, isEmpty);
      expect(result.title, 'Only a title');
    });
  });

  group('ExtractorSites.match', () {
    test('matches a bare host and ignores case, port and whitespace', () {
      expect(ExtractorSites.match('  https://WWW.YouTube.COM/watch?v=1  ')?.name,
          'YouTube');
      expect(
        ExtractorSites.match('https://m.youtube.com:443/watch?v=1')?.name,
        'YouTube',
      );
      expect(ExtractorSites.match('https://fb.me/x')?.name, 'Facebook');
      expect(ExtractorSites.match('https://www.facebook.com/x')?.name,
          'Facebook');
    });

    test('ignores the path, the query and the fragment', () {
      expect(
        ExtractorSites.match('https://x.com/a/status/1?s=20#reply')?.name,
        'X',
      );
      expect(
        ExtractorSites.match('https://www.tiktok.com/@a/video/1?is_copy_url=1')
            ?.name,
        'TikTok',
      );
    });

    test('is not fooled by a supported site in the path or the userinfo', () {
      expect(
        ExtractorSites.match('https://evil.example/youtube.com/watch?v=1'),
        isNull,
      );
      expect(
        ExtractorSites.match('https://youtube.com@evil.example/watch?v=1'),
        isNull,
      );
      expect(
        ExtractorSites.match('https://evil.example/?next=https://youtu.be/x'),
        isNull,
      );
      expect(ExtractorSites.match('https://myyoutube.com/watch?v=1'), isNull);
      expect(ExtractorSites.match('https://youtube.co/watch?v=1'), isNull);
    });

    test('has no opinion on links without a host', () {
      // Only absolute URLs reach the parser: the browser hands it page URLs.
      expect(ExtractorSites.match('youtube.com/watch?v=1'), isNull);
      expect(ExtractorSites.match('https://'), isNull);
      expect(ExtractorSites.match('mailto:someone@youtube.com'), isNull);
      expect(ExtractorSites.match('/watch?v=1'), isNull);
      expect(ExtractorSites.match('   '), isNull);
    });

    test('claims every host each extractor lists', () {
      for (final site in ExtractorSites.all) {
        for (final host in site.hosts) {
          expect(ExtractorSites.match('https://$host/x')?.name, site.name,
              reason: '$host belongs to ${site.name}');
          expect(ExtractorSites.match('https://m.$host/x')?.name, site.name,
              reason: 'a subdomain of $host belongs to ${site.name}');
        }
      }
    });
  });

  group('ExtractorResultMedia', () {
    ExtractorResult resultWith(List<dynamic> formats) =>
        ExtractorResult.fromMap({
          'title': 'A clip',
          'site': 'YouTube',
          'formats': formats,
        });

    test('defaults the container and the label of a format', () {
      final item = resultWith([
        {'url': 'https://example.invalid/v', 'container': ''},
      ]).toMediaItem(siteName: 'YouTube', url: 'https://youtu.be/x');

      expect(item, isNotNull);
      final format = item!.formats.single;
      expect(format.container, 'mp4');
      expect(format.qualityBadge, isNull);
      expect(format.sizeBytes, isNull);
      expect(item.previewStreamUrl, 'https://example.invalid/v');
      expect(item.id, 'site_${'https://youtu.be/x'.hashCode}');
    });
  });
}
