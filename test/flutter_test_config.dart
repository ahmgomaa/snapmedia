import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

/// Loads real typefaces before any test runs, so widget tests and goldens draw
/// actual text instead of the placeholder test font.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadTestFonts();
  await testMain();
}
