import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/screens/app_shell.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

void main() {
  group('Locale resolution', () {
    testWidgets('an Arabic phone gets English and a left-to-right layout',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('ar', 'EG'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await _pumpApp(tester);

      // The phone's language is Arabic, but the app ships English only, so
      // this is what a user on that phone sees.
      expect(
        Directionality.of(tester.element(find.byType(AppShell))),
        TextDirection.ltr,
      );
      expect(find.text('My Files'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('ملفاتي'), findsNothing);
      expect(find.text('الرئيسية'), findsNothing);
    });

    testWidgets('an English phone stays left-to-right', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('en', 'US'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await _pumpApp(tester);

      expect(
        Directionality.of(tester.element(find.byType(AppShell))),
        TextDirection.ltr,
      );
      expect(find.text('My Files'), findsOneWidget);
      expect(find.text('ملفاتي'), findsNothing);
    });

    testWidgets('a language the app does not have falls back to English',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('fr', 'FR'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await _pumpApp(tester);

      expect(
        Directionality.of(tester.element(find.byType(AppShell))),
        TextDirection.ltr,
      );
      expect(find.text('My Files'), findsOneWidget);
    });
  });

  group('English only', () {
    test('the app declares one locale, and it is English', () {
      expect(
        AppLocalizations.supportedLocales.map((l) => l.languageCode).toList(),
        ['en'],
      );
    });

    test('no Arabic translation file ships', () {
      expect(File('lib/l10n/app_ar.arb').existsSync(), isFalse);
      expect(File('lib/l10n/app_localizations_ar.dart').existsSync(), isFalse);
    });

    test('no Arabic Android string resources ship', () {
      expect(
        Directory('android/app/src/main/res/values-ar').existsSync(),
        isFalse,
        reason: 'an Arabic phone must not pick up Arabic native strings',
      );
    });
  });
}

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();

  final settings = SettingsService();
  await settings.init(prefs);

  final downloads = DownloadManagerService(settingsService: settings);
  await downloads.init(prefs);

  await tester.pumpWidget(
    SnapMediaApp(settingsService: settings, downloadManager: downloads),
  );
  await tester.pumpAndSettle();
}
