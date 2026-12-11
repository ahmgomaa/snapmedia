import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/theme/app_theme.dart';
import 'package:snapmedia/widgets/media_thumbnail.dart';

/// A thumbnail sits inside list rows, so it must not subscribe to MediaQuery:
/// any MediaQuery change (the keyboard opening, for one) would rebuild every
/// visible row. It reads the pixel ratio from the View instead, which only
/// changes when the FlutterView itself does.
///
/// The dependency check is structural because `Element.dependencies` is not
/// public: the guard is that the widget's source contains no MediaQuery call.
void main() {
  test('media_thumbnail.dart never touches MediaQuery', () {
    final source = File('lib/widgets/media_thumbnail.dart').readAsStringSync();
    expect(
      source.contains('MediaQuery.'),
      isFalse,
      reason:
          'MediaThumbnail is built once per list row; a MediaQuery dependency '
          'rebuilds every row when the keyboard opens. Use View.of(context) '
          'or take the ratio as a parameter.',
    );
  });

  testWidgets('renders at its layout size whatever the MediaQuery says', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(411, 915),
            devicePixelRatio: 3.0,
          ),
          child: const Scaffold(
            body: Center(
              child: MediaThumbnail(
                thumbnailUrl: '',
                width: 64,
                height: 44,
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(MediaThumbnail)), const Size(64, 44));
  });
}
