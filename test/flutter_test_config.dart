import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

/// Loads real typefaces before any test runs, so widget tests and goldens draw
/// actual text instead of the placeholder test font.
///
/// It also gives the download engine's channels a silent stand-in. The engine
/// lives on the Android side, and an EventChannel nobody answers keeps the
/// test's stream open and hangs the run ("Cannot close sink while adding
/// stream"). With this, a test that builds the real client hears "nothing
/// queued" instead of stalling, and a test that wants its own answers installs
/// its own handler on top.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadTestFonts();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('com.snapmedia.app/downloads'),
    (call) async => null,
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('com.snapmedia.app/downloads/progress'),
    (call) async => null,
  );

  await testMain();
}
