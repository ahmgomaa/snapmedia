import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/screens/help_screen.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';
import 'package:snapmedia/theme/app_theme.dart';

void main() {
  final document = File('docs/help-en.md').readAsStringSync();

  group('the help document matches the app', () {
    test('says YouTube resolves, and that some videos ask for a sign-in', () {
      expect(
        document.contains('YouTube, TikTok, X and Facebook links'),
        isTrue,
      );
      expect(document.contains('ask you to sign in'), isTrue);
      expect(document.contains('does not resolve'), isFalse);
    });

    test('says in-app downloads raise no notification, and shared ones do', () {
      expect(document.contains('It does not raise a notification'), isTrue);
      expect(document.contains('does raise a notification'), isTrue);
    });

    test('says Recommended is preselected at or below 1080p', () {
      expect(
        document.contains('marked Recommended and is already selected'),
        isTrue,
      );
      expect(document.contains('1080p'), isTrue);
    });

    test('says sharing takes a link, not a file', () {
      expect(document.contains('Sharing takes a link, not a media file'), isTrue);
    });

    test('names the two save locations', () {
      expect(document.contains("app's own storage"), isTrue);
      expect(document.contains('Download/SnapMedia'), isTrue);
    });

    test('ships no internal notes', () {
      expect(document.toLowerCase().contains('points to confirm'), isFalse);
      expect(document.toLowerCase().contains('confirm on your build'), isFalse);
      expect(document.toLowerCase().contains('snapshot'), isFalse);
      expect(document.toLowerCase().contains('notes say'), isFalse);
    });

    test('is English only', () {
      final arabic = RegExp(r'[\u0600-\u06FF]');
      expect(arabic.hasMatch(document), isFalse);
      expect(File('docs/help-ar.md').existsSync(), isFalse);
    });
  });

  group('help screen', () {
    testWidgets('renders the document and its headings', (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.darkTheme, home: const HelpScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('SnapMedia: in-app help'), findsOneWidget);
      expect(find.text('What works'), findsOneWidget);
      expect(find.text('Choosing a format and quality'), findsOneWidget);
    });

    testWidgets('the Me tab opens help', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsService();
      await settings.init(prefs);
      final downloads = DownloadManagerService(settingsService: settings);
      await downloads.init(prefs);

      await tester.pumpWidget(
        SnapMediaApp(settingsService: settings, downloadManager: downloads),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Me'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      final row = find.text('How to use SnapMedia');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(row);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.widgetWithText(AppBar, 'Help'), findsOneWidget);
    });
  });
}
