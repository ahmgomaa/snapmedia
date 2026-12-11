import 'dart:io';

import 'package:flutter/services.dart';

/// True once an Arabic-capable face was loaded next to Roboto. Goldens that
/// need Arabic glyphs are skipped when it is false, so the suite does not fail
/// on a machine that has no Arabic font installed.
bool arabicFontAvailable = false;

/// Loads real font files for `flutter test`.
///
/// The test runner's default font draws text as blocks, which makes goldens
/// useless as visual evidence. Only typefaces are loaded here: layout, colour,
/// spacing and widget code stay exactly what the app ships.
Future<void> loadTestFonts() async {
  final materialFonts = _firstExistingDir([
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      '$root/bin/cache/artifacts/material_fonts',
    // flutter_tester lives in bin/cache/artifacts/engine/<platform>/.
    '${File(Platform.resolvedExecutable).parent.parent.path}/material_fonts',
  ]);

  final arabicDirs = _existingDirs([
    '/usr/share/fonts/truetype/noto',
    '/usr/share/fonts/opentype/noto',
    '/usr/local/share/fonts',
    '/System/Library/Fonts/Supplemental',
  ]);

  final robotoFiles = <String>[];
  if (materialFonts != null) {
    robotoFiles.addAll([
      '${materialFonts.path}/Roboto-Regular.ttf',
      '${materialFonts.path}/Roboto-Medium.ttf',
      '${materialFonts.path}/Roboto-Bold.ttf',
      '${materialFonts.path}/Roboto-Black.ttf',
    ]);
  }
  final arabicFiles = <String>[
    for (final dir in arabicDirs) ...[
      '${dir.path}/NotoSansArabic-Regular.ttf',
      '${dir.path}/NotoSansArabic-Medium.ttf',
      '${dir.path}/NotoSansArabic-SemiBold.ttf',
      '${dir.path}/NotoSansArabic-Bold.ttf',
    ],
  ];

  await _loadFamily('Roboto', robotoFiles);
  await _loadFamily('MaterialIcons', [
    if (materialFonts != null)
      '${materialFonts.path}/MaterialIcons-Regular.otf',
  ]);

  // Arabic is registered as its own family. It is reached through
  // fontFamilyFallback in the Arabic golden, because a loaded family does not
  // fall back per glyph to another face of the same family.
  final arabicLoaded = await _loadFamily('ArabicFallback', arabicFiles);
  arabicFontAvailable = arabicLoaded.isNotEmpty;
}

Future<List<String>> _loadFamily(String family, List<String> paths) async {
  final loader = FontLoader(family);
  final loaded = <String>[];
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    loaded.add(path);
  }
  if (loaded.isNotEmpty) {
    await loader.load();
  }
  return loaded;
}

Directory? _firstExistingDir(List<String> candidates) {
  final dirs = _existingDirs(candidates);
  return dirs.isEmpty ? null : dirs.first;
}

List<Directory> _existingDirs(List<String> candidates) {
  final found = <Directory>[];
  for (final candidate in candidates) {
    final dir = Directory(candidate);
    if (dir.existsSync()) found.add(dir);
  }
  return found;
}
