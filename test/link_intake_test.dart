import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/services/clipboard_link_offer.dart';
import 'package:snapmedia/services/deep_link_service.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/link_intake_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/utils/link_urls.dart';
import 'package:snapmedia/widgets/app_bottom_bar.dart';

/// The Link tab is index 1 of the shell.
const int _linkTab = 1;

const MethodChannel _extractorChannel =
    MethodChannel('com.snapmedia.app/extractor');
const MethodChannel _deepLinkChannel =
    MethodChannel(DeepLinkService.channelName);

/// Answers `resolve` with one video format, so the Link tab has something to
/// show without a device or a network.
void _answerResolve({String title = 'A YouTube clip'}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_extractorChannel, (call) async {
    if (call.method != 'resolve') return null;
    return <String, dynamic>{
      'title': title,
      'author': 'someone',
      'thumbnailUrl': '',
      'site': 'YouTube',
      'logLine': 'youtube: 1 format',
      'durationSeconds': 12,
      'formats': <dynamic>[
        <String, dynamic>{
          'label': '360p MP4',
          'url': 'https://example.invalid/v.mp4',
          'container': 'mp4',
          'kind': 'video',
          'quality': '360p',
          'sizeBytes': 1024,
          'headers': <String, dynamic>{},
        },
      ],
    };
  });
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_extractorChannel, null);
  });
}

/// The link the app was launched with, as the native side would report it.
/// Null is an ordinary launch from the launcher.
void _launchWith(String? url) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_deepLinkChannel, (call) async {
    if (call.method == 'getInitialLink') return url;
    return null;
  });
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_deepLinkChannel, null);
  });
}

/// A link that arrives while the app is already running.
Future<void> _deliverWarmLink(String url) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
    DeepLinkService.channelName,
    const StandardMethodCodec().encodeMethodCall(MethodCall('onLink', url)),
    (_) {},
  );
}

Future<void> _pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  String? clipboardText,
  String? launchLink,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(prefs);
  final sharedPrefs = await SharedPreferences.getInstance();
  final settings = SettingsService();
  await settings.init(sharedPrefs);
  final downloads = DownloadManagerService(settingsService: settings);
  await downloads.init(sharedPrefs);

  // Always answered: with no native side the launch-link call would wait
  // forever, the way it does on a platform that has no handler for it.
  _launchWith(launchLink);
  final offer = clipboardText == null
      ? null
      : ClipboardLinkOffer(
          prefs: sharedPrefs,
          read: () async => clipboardText,
        );

  await tester.pumpWidget(
    SnapMediaApp(
      settingsService: settings,
      downloadManager: downloads,
      clipboardOffer: offer,
    ),
  );
  await tester.pumpAndSettle();
}

int _selectedTab(WidgetTester tester) =>
    tester.widget<AppBottomBar>(find.byType(AppBottomBar)).selectedIndex;

String _linkFieldText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first).controller?.text ?? '';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LinkUrls', () {
    test('finds the link inside a sentence and trims the full stop', () {
      expect(
        LinkUrls.firstHttpUrl('look at this https://youtu.be/abc.'),
        'https://youtu.be/abc',
      );
      expect(LinkUrls.firstHttpUrl('nothing here'), isNull);
      expect(LinkUrls.firstHttpUrl(null), isNull);
    });

    test('reads a host typed without a scheme as https', () {
      expect(LinkUrls.webLink('youtu.be/abc'), 'https://youtu.be/abc');
      expect(
        LinkUrls.webLink('  https://www.tiktok.com/@a/video/1  '),
        'https://www.tiktok.com/@a/video/1',
      );
    });

    test('refuses text that is not a web link', () {
      expect(LinkUrls.webLink(''), '');
      expect(LinkUrls.webLink('not a url'), '');
      expect(LinkUrls.webLink('3.5'), '');
      expect(LinkUrls.webLink('ftp://example.com/x.mp4'), '');
    });

    test('knows the sites it has an extractor for', () {
      for (final url in const [
        'https://youtube.com/watch?v=1',
        'https://m.youtube.com/watch?v=1',
        'https://youtu.be/abc',
        'https://www.tiktok.com/@a/video/1',
        'https://vm.tiktok.com/x/',
        'https://x.com/a/status/1',
        'https://twitter.com/a/status/1',
        'https://web.facebook.com/watch/?v=1',
        'https://fb.watch/x/',
      ]) {
        expect(LinkUrls.isSupported(url), isTrue, reason: url);
      }
      for (final url in const [
        'https://archive.org/details/movies',
        'https://example.com/clip.mp4',
        'https://youtube.com.evil.example/watch?v=1',
        'https://fakex.com/a/status/1',
      ]) {
        expect(LinkUrls.isSupported(url), isFalse, reason: url);
      }
    });

    test('skips a link no extractor answers for', () {
      expect(
        LinkUrls.firstSupportedLink(
          'see https://archive.org/details/x then https://x.com/a/status/1',
        ),
        'https://x.com/a/status/1',
      );
      expect(
        LinkUrls.firstSupportedLink('just https://archive.org/details/x'),
        isNull,
      );
    });
  });

  group('LinkIntakeService', () {
    test('queues a link once and hands it over once', () {
      final intake = LinkIntakeService();
      addTearDown(intake.dispose);
      var notifications = 0;
      intake.addListener(() => notifications++);

      intake.submit('youtu.be/abc', source: LinkSource.deepLink);

      expect(notifications, 1);
      expect(intake.pending?.url, 'https://youtu.be/abc');
      expect(intake.pending?.source, LinkSource.deepLink);

      expect(intake.take()?.url, 'https://youtu.be/abc');
      expect(intake.pending, isNull);
      expect(intake.take(), isNull);
    });

    test('ignores text that holds no web link', () {
      final intake = LinkIntakeService();
      addTearDown(intake.dispose);
      var notifications = 0;
      intake.addListener(() => notifications++);

      intake.submit('good morning', source: LinkSource.clipboard);

      expect(intake.pending, isNull);
      expect(notifications, 0);
    });
  });

  group('ClipboardLinkOffer', () {
    Future<ClipboardLinkOffer> offerWith(
      String clipboard, {
      SharedPreferences? prefs,
    }) async {
      final shared = prefs ?? await SharedPreferences.getInstance();
      return ClipboardLinkOffer(prefs: shared, read: () async => clipboard);
    }

    test('offers a supported link once, then never again', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await offerWith(
        'watch this https://www.tiktok.com/@a/video/1',
      );
      addTearDown(first.dispose);

      await first.check();

      expect(first.hasOffer, isTrue);
      expect(first.url, 'https://www.tiktok.com/@a/video/1');

      first.dismiss();
      expect(first.hasOffer, isFalse);

      // The same link in a fresh app: it was offered already, so it stays quiet.
      final second = await offerWith(
        'watch this https://www.tiktok.com/@a/video/1',
      );
      addTearDown(second.dispose);
      await second.check();
      expect(second.hasOffer, isFalse);
    });

    test('offers a different link the next time', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await offerWith('https://youtu.be/one');
      addTearDown(first.dispose);
      await first.check();
      first.dismiss();

      final second = await offerWith('https://youtu.be/two');
      addTearDown(second.dispose);
      await second.check();

      expect(second.url, 'https://youtu.be/two');
    });

    test('hands the link back once', () async {
      SharedPreferences.setMockInitialValues({});
      final offer = await offerWith('https://x.com/a/status/1');
      addTearDown(offer.dispose);
      await offer.check();

      expect(offer.take(), 'https://x.com/a/status/1');
      expect(offer.hasOffer, isFalse);
      expect(offer.take(), isNull);
    });

    test('stays quiet for a link no site extractor answers for', () async {
      SharedPreferences.setMockInitialValues({});
      final offer = await offerWith('https://archive.org/details/movies');
      addTearDown(offer.dispose);

      await offer.check();

      expect(offer.hasOffer, isFalse);
    });

    test('remembers what it offered in the preferences store', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final offer = await offerWith('https://youtu.be/abc', prefs: prefs);
      addTearDown(offer.dispose);

      await offer.check();

      expect(
        prefs.getStringList(ClipboardLinkOffer.prefsKey),
        ['https://youtu.be/abc'],
      );
    });
  });

  group('opening a link with the app', () {
    testWidgets('a cold start lands on the Link tab with the link resolving',
        (tester) async {
      _answerResolve();

      await _pumpApp(tester, launchLink: 'https://youtu.be/dQw4w9WgXcQ');

      expect(_selectedTab(tester), _linkTab);
      expect(_linkFieldText(tester), 'https://youtu.be/dQw4w9WgXcQ');
      expect(find.text('A YouTube clip'), findsOneWidget);
      expect(find.text('360p MP4'), findsOneWidget);
    });

    testWidgets('a link that arrives while the app runs switches to the Link tab',
        (tester) async {
      _answerResolve(title: 'A warm clip');
      await _pumpApp(tester);
      expect(_selectedTab(tester), 0);

      await _deliverWarmLink('https://www.tiktok.com/@a/video/1');
      await tester.pumpAndSettle();

      expect(_selectedTab(tester), _linkTab);
      expect(_linkFieldText(tester), 'https://www.tiktok.com/@a/video/1');
      expect(find.text('A warm clip'), findsOneWidget);
    });

    testWidgets('an unsupported link says so instead of showing a blank screen',
        (tester) async {
      _answerResolve();

      await _pumpApp(tester, launchLink: 'https://archive.org/details/movies');

      expect(_selectedTab(tester), _linkTab);
      expect(
        find.textContaining('SnapMedia reads YouTube, TikTok, X and Facebook'),
        findsOneWidget,
      );
      expect(find.text('A YouTube clip'), findsNothing);
    });

    testWidgets('a native extractor failure reads as a sentence', (tester) async {
      // The link is one of ours, but the extractor cannot read this one.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_extractorChannel, (call) async {
        throw PlatformException(code: 'NO_EXTRACTOR', message: 'no extractor');
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_extractorChannel, null);
      });
      await _pumpApp(tester, launchLink: 'https://youtu.be/dQw4w9WgXcQ');

      expect(
        find.textContaining('SnapMedia does not recognise that link'),
        findsOneWidget,
      );
    });
  });

  group('the clipboard offer', () {
    testWidgets('offers a copied link, and Paste opens it on the Link tab',
        (tester) async {
      _answerResolve(title: 'A copied clip');

      await _pumpApp(tester, clipboardText: 'https://x.com/a/status/1');

      expect(find.text('Paste link?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('clipboard_offer_paste')));
      await tester.pumpAndSettle();

      expect(find.text('Paste link?'), findsNothing);
      expect(_selectedTab(tester), _linkTab);
      expect(_linkFieldText(tester), 'https://x.com/a/status/1');
      expect(find.text('A copied clip'), findsOneWidget);
    });

    testWidgets('the banner can be dismissed without opening anything',
        (tester) async {
      await _pumpApp(tester, clipboardText: 'https://youtu.be/abc');

      expect(find.text('Paste link?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('clipboard_offer_dismiss')));
      await tester.pumpAndSettle();

      expect(find.text('Paste link?'), findsNothing);
      expect(_selectedTab(tester), 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(ClipboardLinkOffer.prefsKey), [
        'https://youtu.be/abc',
      ]);
    });
  });
}
