import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

/// Renders the Arabic UI to PNGs for the pull request.
///
/// `flutter test` ships only a placeholder font, so Arabic would come out as
/// boxes. Point SNAP_SHOT_FONT_DIR at a directory holding a Latin + Arabic
/// font pair (IBMPlexSansArabic-Regular.ttf and -Bold.ttf work) and run:
///
///   SNAP_SHOT_FONT_DIR=/path/to/fonts \
///     flutter test tool/screenshots/screenshot_test.dart --update-goldens
///
/// The images are written to docs/screenshots/. This file lives outside
/// `test/` on purpose: it is a tool, not part of the suite that CI runs.
void main() {
  setUpAll(_loadFonts);

  testWidgets('home screen in Arabic', (tester) async {
    await _pumpApp(tester);
    await _capture(tester, 'home_ar.png');
  });

  testWidgets('browser screen in Arabic', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.byIcon(Icons.language_outlined));
    await tester.pumpAndSettle();
    await _capture(tester, 'browser_ar.png');
  });

  testWidgets('downloads screen in Arabic', (tester) async {
    await _pumpApp(tester);
    await _openMyFiles(tester);
    await _capture(tester, 'downloads_ar.png');
  });

  testWidgets('downloaded files in Arabic', (tester) async {
    await _pumpApp(tester);
    await _openMyFiles(tester);
    await tester.tap(find.byType(Tab).at(1));
    await tester.pumpAndSettle();
    await _capture(tester, 'files_ar.png');
  });
}

const Key _shotKey = ValueKey<String>('screenshot');

Future<void> _loadFonts() async {
  final dir = Platform.environment['SNAP_SHOT_FONT_DIR'];
  if (dir == null) {
    fail('Set SNAP_SHOT_FONT_DIR to a directory holding the Arabic UI fonts.');
  }

  final files = <File>[];
  for (final name in <String>[
    'IBMPlexSansArabic-Regular.ttf',
    'IBMPlexSansArabic-SemiBold.ttf',
    'IBMPlexSansArabic-Bold.ttf',
  ]) {
    final file = File('$dir/$name');
    if (file.existsSync()) files.add(file);
  }
  if (files.isEmpty) {
    fail('No .ttf font found in $dir');
  }

  // Text styles that name no family (the chip labels, for one) use the test
  // engine's placeholder font, which draws every glyph as a box, so the same
  // faces are registered under that family name too.
  for (final family in <String>[
    'Roboto',
    'FlutterTest',
    'sans-serif',
    'DejaVu Sans',
    'Ahem',
    '',
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        Future<ByteData>.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
  }

  // Icons come from the Material icon font that ships with the SDK; without it
  // every Icon renders as a box.
  final iconFont = File(
    '${_flutterRoot()}/bin/cache/artifacts/material_fonts/'
    'MaterialIcons-Regular.otf',
  );
  if (!iconFont.existsSync()) {
    fail('MaterialIcons-Regular.otf not found at ${iconFont.path}');
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future<ByteData>.value(
          ByteData.sublistView(iconFont.readAsBytesSync()),
        ),
      ))
      .load();
}

String _flutterRoot() {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  // <root>/bin/cache/dart-sdk/bin/dart -> <root>
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 4; i++) {
    dir = dir.parent;
  }
  return dir.path;
}

Future<void> _pumpApp(WidgetTester tester) async {
  // flutter_test draws shadows as solid outlines; the screenshots should show
  // the app as it really paints.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  tester.view.physicalSize = const Size(824, 1830);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.localesTestValue = const <Locale>[
    Locale('ar', 'EG'),
  ];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);

  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(<String, Object>{
    'snapmedia_download_tasks': jsonEncode(<Map<String, Object?>>[
      {
        'id': 'dl_running',
        'mediaTitle': 'Big Buck Bunny (Blender Open Movie)',
        'thumbnailUrl': '',
        'sourceName': 'Archive.org',
        'formatLabel': '720p Surround MP4',
        'container': 'mp4',
        'isAudio': false,
        'requiresAudioExtraction': false,
        'url': 'https://example.invalid/big_buck_bunny_720p.mp4',
        'savePath': '/tmp/snapmedia/big_buck_bunny_720p.mp4',
        'status': 'downloading',
        'headers': <String, String>{},
        'downloadedBytes': 15466496,
        'totalBytes': 61878609,
        'speedBytesPerSec': 0,
        'errorMessage': null,
        'createdAt': '2026-12-11T09:15:00.000Z',
      },
      {
        'id': 'dl_done_video',
        'mediaTitle': 'Cosmos Laundromat: First Cycle',
        'thumbnailUrl': '',
        'sourceName': 'Archive.org',
        'formatLabel': '1080p MP4',
        'container': 'mp4',
        'isAudio': false,
        'requiresAudioExtraction': false,
        'url': 'https://example.invalid/cosmos_laundromat_1080p.mp4',
        'savePath': '/tmp/snapmedia/cosmos_laundromat_1080p.mp4',
        'status': 'completed',
        'headers': <String, String>{},
        'downloadedBytes': 402653184,
        'totalBytes': 402653184,
        'speedBytesPerSec': 0,
        'errorMessage': null,
        'createdAt': '2026-12-10T20:04:00.000Z',
      },
      {
        'id': 'dl_done_audio',
        'mediaTitle': 'Ambient Chill Acoustic Loop',
        'thumbnailUrl': '',
        'sourceName': 'Archive.org',
        'formatLabel': 'M4A Audio',
        'container': 'm4a',
        'isAudio': true,
        'requiresAudioExtraction': true,
        'url': 'https://example.invalid/ambient_chill.m4a',
        'savePath': '/tmp/snapmedia/ambient_chill.m4a',
        'status': 'completed',
        'headers': <String, String>{},
        'downloadedBytes': 8493465,
        'totalBytes': 8493465,
        'speedBytesPerSec': 0,
        'errorMessage': null,
        'createdAt': '2026-12-09T18:30:00.000Z',
      },
    ]),
  });
  final prefs = await SharedPreferences.getInstance();

  final settings = SettingsService();
  await settings.init(prefs);
  // The default is the dark theme; the screenshots use the light one so the
  // text stays readable in the pull request.
  await settings.setThemeMode(ThemeMode.light);

  final downloads = DownloadManagerService(settingsService: settings);
  await downloads.init(prefs);

  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: SnapMediaApp(
        settingsService: settings,
        downloadManager: downloads,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMyFiles(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.folder_outlined));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byKey(_shotKey),
    matchesGoldenFile('../../docs/screenshots/$name'),
  );
}
