import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/l10n/failure_messages.dart';
import 'package:snapmedia/models/failure_cause.dart';

void main() {
  group('Cause classification', () {
    DioException response(int status) => DioException(
          requestOptions: RequestOptions(path: 'https://example.test/x.mp4'),
          response: Response<void>(
            requestOptions: RequestOptions(path: 'https://example.test/x.mp4'),
            statusCode: status,
          ),
        );

    test('a 403, 404 or 410 from the media host is an expired link', () {
      for (final status in [403, 404, 410]) {
        expect(
          classifyDownloadFailure(response(status)),
          FailureCause.linkExpired,
          reason: 'status $status',
        );
      }
    });

    test('a socket failure is a network failure', () {
      expect(
        classifyDownloadFailure(const SocketException('failed host lookup')),
        FailureCause.network,
      );
      expect(
        classifyDownloadFailure(
          DioException(
            requestOptions: RequestOptions(path: 'https://example.test/x.mp4'),
            type: DioExceptionType.connectionError,
          ),
        ),
        FailureCause.network,
      );
    });

    test('a full device is no space, not a network problem', () {
      expect(
        classifyDownloadFailure(
          const FileSystemException(
            'Cannot write file',
            '/storage/emulated/0/Download/x.mp4',
            OSError('No space left on device', 28),
          ),
        ),
        FailureCause.noSpace,
      );
    });

    test('a refused write is a permission problem', () {
      expect(
        classifyDownloadFailure(
          const FileSystemException(
            'Cannot open file',
            '/storage/emulated/0/Download/x.mp4',
            OSError('Permission denied', 13),
          ),
        ),
        FailureCause.permission,
      );
    });

    test('anything else stays unknown rather than being guessed', () {
      expect(classifyDownloadFailure(StateError('boom')), FailureCause.unknown);
    });

    test('a link the extractor has no reader for is an unknown link', () {
      expect(
        classifyExtractorFailure('NO_EXTRACTOR'),
        FailureCause.unknownLink,
      );
      expect(classifyExtractorFailure(null), FailureCause.extractorFailed);
      expect(
        classifyExtractorFailure('SOMETHING_ELSE'),
        FailureCause.extractorFailed,
      );
    });
  });

  group('One sentence per cause', () {
    late AppLocalizations english;

    setUpAll(() async {
      english = await AppLocalizations.delegate.load(const Locale('en'));
    });

    test('every cause has its own sentence', () {
      for (final cause in FailureCause.values) {
        expect(
          failureMessage(english, cause).trim(),
          isNotEmpty,
          reason: '$cause',
        );
      }

      // Each cause reads differently from every other one.
      final messages = <String>{
        for (final cause in FailureCause.values) failureMessage(english, cause),
      };
      expect(messages, hasLength(FailureCause.values.length));
    });

    test('no message claims the site changed or that an update exists', () {
      // The app cannot know either, so it must not say them.
      const forbidden = ['update', 'changed', 'new version'];
      for (final cause in FailureCause.values) {
        final message = failureMessage(english, cause).toLowerCase();
        for (final word in forbidden) {
          expect(
            message.contains(word),
            isFalse,
            reason: '"$word" in: $message',
          );
        }
      }
    });

    test('the expired-link copy tells the user to fetch a fresh link', () {
      expect(
        failureMessage(english, FailureCause.linkExpired).toLowerCase(),
        contains('fresh link'),
      );
    });
  });
}
