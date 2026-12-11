import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/widgets/text_isolation.dart';
import 'package:snapmedia/main.dart';
import 'package:snapmedia/screens/app_shell.dart';
import 'package:snapmedia/services/download_manager_service.dart';
import 'package:snapmedia/services/settings_service.dart';

void main() {
  group('Locale resolution', () {
    testWidgets('an Arabic phone gets Arabic and a right-to-left layout',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('ar', 'EG'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await _pumpApp(tester);

      expect(
        Directionality.of(tester.element(find.byType(AppShell))),
        TextDirection.rtl,
      );
      expect(find.text('ملفاتي'), findsOneWidget);
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('الصق رابط فيديو أو صوت'), findsOneWidget);
      expect(find.text('My Files'), findsNothing);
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

  group('Arabic strings', () {
    test('plurals pick the Arabic form the count asks for', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));

      expect(l10n.itemsInQueue(1), 'عنصر واحد في الانتظار');
      expect(l10n.itemsInQueue(2), 'عنصران في الانتظار');
      expect(l10n.itemsInQueue(3), '3 عناصر في الانتظار');
      expect(l10n.itemsInQueue(11), '11 عنصرًا في الانتظار');
      expect(l10n.storageSummary(1, '2.0 MB'), 'ملف واحد · 2.0 MB');
    });

    test('technical words stay in Latin script', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));

      expect(l10n.downloadFormat('720p MP4', '12.4 MB'), contains('MP4'));
      expect(l10n.downloadFormat('720p MP4', '12.4 MB'), contains('MB'));
      expect(l10n.wifiOnlyDownloads, contains('Wi-Fi'));
      expect(l10n.downloadFormat('720p MP4', '12.4 MB'), contains('12.4 MB'));
    });
  });

  group('Bidi isolation', () {
    test('Latin runs are isolated from the Arabic around them', () {
      expect(isolateLtr('clip.mp4'), '\u2066clip.mp4\u2069');
    });

    test('a file name and size keep their order inside an Arabic label',
        () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ar'));
      final label = l10n.downloadFormat(
        isolateLtr('Big Buck Bunny 720p.mp4'),
        isolateLtr('59.0 MB'),
      );

      expect(label, startsWith('تنزيل '));
      expect(label, contains('\u2066Big Buck Bunny 720p.mp4\u2069'));
      expect(label, contains('\u206659.0 MB\u2069'));
    });
  });

  group('Android resources', () {
    test('every English native string has an Arabic translation', () {
      final english = _stringNames(
        File('android/app/src/main/res/values/strings_extractor.xml'),
      );
      final arabic = _stringNames(
        File('android/app/src/main/res/values-ar/strings_extractor.xml'),
      );

      expect(english, isNotEmpty);
      expect(arabic, containsAll(english));
      expect(arabic.length, english.length);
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

Set<String> _stringNames(File file) {
  final source = file.readAsStringSync();
  return RegExp(r'<string name="([^"]+)"')
      .allMatches(source)
      .map((match) => match.group(1)!)
      .toSet();
}
