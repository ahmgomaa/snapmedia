import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/open_media_api_service.dart';
import 'package:snapmedia/services/restricted_domain_policy.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/services/vault_service.dart';

void main() {
  group('RestrictedDomainPolicy', () {
    test('blocks DRM and download-restricted platforms', () {
      const restrictedUrls = [
        'https://youtube.com/watch?v=dQw4w9WgXcQ',
        'https://www.youtube.com/shorts/abc',
        'https://youtu.be/dQw4w9WgXcQ',
        'https://www.netflix.com/title/80057281',
        'https://open.spotify.com/track/123',
        'https://www.tiktok.com/@user/video/1',
        'https://www.instagram.com/reel/xyz',
        'https://www.facebook.com/watch/?v=123',
        'https://www.twitch.tv/videos/123',
      ];
      for (final url in restrictedUrls) {
        expect(
          RestrictedDomainPolicy.isRestrictedUrl(url),
          isTrue,
          reason: 'Expected $url to be marked restricted',
        );
      }
    });

    test('permits open media archives and direct non-DRM URLs', () {
      const allowedUrls = [
        'https://archive.org/details/BigBuckBunny_124',
        'https://commons.wikimedia.org/wiki/Category:Videos',
        'https://example.com/media/clip.mp4',
        'https://www.nasa.gov/multimedia/',
      ];
      for (final url in allowedUrls) {
        expect(
          RestrictedDomainPolicy.isRestrictedUrl(url),
          isFalse,
          reason: 'Expected $url to be permitted',
        );
      }

      expect(
        RestrictedDomainPolicy.isDirectMediaUrl(
            'https://example.com/sample/song.mp3'),
        isTrue,
      );
      expect(
        RestrictedDomainPolicy.isDirectMediaUrl(
            'https://example.com/page.html'),
        isFalse,
      );
    });
  });

  group('OpenMediaApiService parsers', () {
    test('parses Archive.org metadata with string numbers and subdirs', () {
      final doc = OpenMediaApiService.parseArchiveSearchDoc({
        'identifier': 'BigBuckBunny_124',
        'title': ['Big Buck Bunny'],
        'creator': 'Blender Foundation',
        'mediatype': 'movies',
      });
      expect(doc, isNotNull);
      expect(doc!.id, 'BigBuckBunny_124');
      expect(doc.title, 'Big Buck Bunny');
      expect(
        doc.thumbnailUrl,
        'https://archive.org/services/img/BigBuckBunny_124',
      );

      final files = [
        {
          'name': 'Content/big_buck_bunny_720p_surround.mp4',
          'format': 'h.264',
          'size': '61878609',
          'height': '360',
          'width': '640',
          'length': '596.5',
        },
        {
          'name': 'Content/big_buck_bunny_720p_surround.ogv',
          'format': 'Ogg Video',
          'size': '46935223',
          'height': '300',
          'length': '596.48',
        },
        {
          'name': 'BigBuckBunny_124_meta.xml',
          'format': 'Metadata',
          'size': '1024',
        },
      ];

      final formats = OpenMediaApiService.parseArchiveMetadataFiles(
        'BigBuckBunny_124',
        files,
      );
      final duration = OpenMediaApiService.extractArchiveDurationSeconds(files);

      expect(duration, 597);
      expect(formats.length, 3);
      expect(formats.first.requiresAudioExtraction, isTrue);
      expect(formats.first.container, 'm4a');
      expect(
        formats[1].url,
        'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4',
      );
      expect(formats[1].sizeBytes, 61878609);
      expect(formats[1].isAudio, isFalse);
    });

    test('parses Wikimedia Commons query response', () {
      final items = OpenMediaApiService.parseWikimediaResponse({
        'query': {
          'pages': {
            '176224114': {
              'title': 'File:Nature_montage.webm',
              'imageinfo': [
                {
                  'url':
                      'https://upload.wikimedia.org/wikipedia/commons/4/49/Nature_montage.webm',
                  'thumburl':
                      'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/49/Nature_montage.webm/500px.jpg',
                  'mime': 'video/webm',
                  'size': 64378209,
                  'width': 1920,
                  'height': 1080,
                },
              ],
            },
          },
        },
      });

      expect(items, hasLength(1));
      expect(items.first.title, 'Nature montage');
      expect(items.first.sourceName, 'Wikimedia');
      expect(items.first.formats.first.container, 'webm');
      expect(items.first.formats.first.qualityBadge, 'HD');
    });
  });

  group('VaultService', () {
    test('supports PIN setup, lock/unlock, rejection, and recovery reset',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = VaultService();
      await vault.init(prefs);

      expect(vault.isPinConfigured, isFalse);
      expect(vault.isUnlocked, isFalse);

      final created = await vault.setupPin('4829', recoveryAnswer: 'Cairo');
      expect(created, isTrue);
      expect(vault.isPinConfigured, isTrue);
      expect(vault.isUnlocked, isTrue);

      vault.lock();
      expect(vault.isUnlocked, isFalse);

      expect(vault.verifyAndUnlock('0000'), isFalse);
      expect(vault.isUnlocked, isFalse);

      expect(vault.verifyAndUnlock('4829'), isTrue);
      expect(vault.isUnlocked, isTrue);

      vault.lock();
      expect(await vault.resetWithRecovery('wrong', '1357'), isFalse);
      expect(await vault.resetWithRecovery('cairo', '1357'), isTrue);
      expect(vault.isUnlocked, isTrue);

      vault.lock();
      expect(vault.verifyAndUnlock('4829'), isFalse);
      expect(vault.verifyAndUnlock('1357'), isTrue);
    });
  });

  group('SnapMediaApp widget tests', () {
    testWidgets(
      'renders tabs, curated cards, format picker sheet, PIN vault setup, and theme toggle',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final settings = SettingsService();
        await settings.init(prefs);

        final vault = VaultService();
        await vault.init(prefs);

        final downloads = DownloadManagerService(
          settingsService: settings,
          vaultService: vault,
        );
        await downloads.init(prefs);

        await tester.pumpWidget(
          SnapMediaApp(
            settingsService: settings,
            vaultService: vault,
            downloadManager: downloads,
          ),
        );
        await tester.pumpAndSettle();

        // Verify all 4 primary bottom navigation tabs exist.
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Browser'), findsOneWidget);
        expect(find.text('My Files'), findsOneWidget);
        expect(find.text('Me'), findsOneWidget);

        // Verify curated feed item renders on Home.
        expect(find.text('Big Buck Bunny (Blender Open Movie)'), findsOneWidget);

        // Open FormatPickerSheet from download button on first card.
        final dlBtn = find.byKey(const Key('download_btn_BigBuckBunny_124'));
        await tester.scrollUntilVisible(
          dlBtn,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(dlBtn);
        await tester.pumpAndSettle();

        expect(find.text('Music & Audio'), findsOneWidget);
        expect(find.text('Video Resolution'), findsOneWidget);
        expect(find.text('Extract Audio (M4A)'), findsOneWidget);
        expect(find.text('720p Surround MP4'), findsOneWidget);

        // Dismiss FormatPickerSheet.
        Navigator.of(tester.element(find.text('Video Resolution'))).pop();
        await tester.pumpAndSettle();

        // Navigate to My Files -> Private Folder tab.
        await tester.tap(find.text('My Files'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Private Folder'));
        await tester.pumpAndSettle();

        expect(find.text('Set Private Folder PIN'), findsOneWidget);

        // Navigate to Me tab and toggle Night Mode -> Standard Light Mode.
        await tester.tap(find.text('Me'));
        await tester.pumpAndSettle();
        expect(settings.isDarkMode, isTrue);

        final themeSwitch = find.byKey(const Key('theme_mode_switch'));
        await tester.ensureVisible(themeSwitch);
        await tester.tap(themeSwitch);
        await tester.pumpAndSettle();
        expect(settings.isDarkMode, isFalse);
      },
    );
  });
}
