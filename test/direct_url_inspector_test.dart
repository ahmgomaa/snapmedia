import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/l10n/app_localizations.dart';
import 'package:snapmedia/models/failure_cause.dart';
import 'package:snapmedia/services/direct_url_inspector.dart';

/// One canned HTTP answer, produced when the inspector probes the link.
typedef Responder = FutureOr<ResponseBody> Function(RequestOptions request);

/// Stands in for the network so a probe can answer, or fail, on demand.
class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.responder);

  final Responder responder;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody body(int statusCode, {String? contentType, int? length}) {
  return ResponseBody(
    Stream<Uint8List>.value(Uint8List(0)),
    statusCode,
    headers: {
      if (contentType != null) 'content-type': [contentType],
      if (length != null) 'content-length': ['$length'],
    },
  );
}

DirectUrlInspector inspectorThat(Responder responder) {
  return DirectUrlInspector(dio: Dio()..httpClientAdapter = FakeHttpAdapter(responder));
}

/// The cause the inspector attaches to its failure, failing the test if it
/// throws anything else (an English FormatException, for example).
FailureCause causeOf(Object error) {
  expect(
    error,
    isA<CauseFailure>(),
    reason: 'the inspector must fail with a cause, not a raw exception',
  );
  return (error as CauseFailure).cause;
}

void main() {
  late AppLocalizations english;
  late AppLocalizations arabic;

  setUpAll(() async {
    english = await AppLocalizations.delegate.load(const Locale('en'));
    arabic = await AppLocalizations.delegate.load(const Locale('ar'));
  });

  test('a link with no host is a link the app does not recognise', () async {
    final inspector = inspectorThat((_) => body(200));
    Object? thrown;
    try {
      await inspector.inspectDirectUrl('https://', english);
    } catch (e) {
      thrown = e;
    }
    expect(causeOf(thrown!), FailureCause.unknownLink);
  });

  test('a page that is not a media file is a link the app does not recognise',
      () async {
    final inspector = inspectorThat(
      (_) => body(200, contentType: 'text/html; charset=utf-8', length: 900),
    );
    Object? thrown;
    try {
      await inspector.inspectDirectUrl(
        'https://example.test/article/page.html',
        english,
      );
    } catch (e) {
      thrown = e;
    }
    expect(causeOf(thrown!), FailureCause.unknownLink);
  });

  test('a probe that never reached the host is a network failure', () async {
    final inspector = inspectorThat(
      (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'no route to host',
      ),
    );
    Object? thrown;
    try {
      await inspector.inspectDirectUrl('https://example.test/watch', english);
    } catch (e) {
      thrown = e;
    }
    expect(causeOf(thrown!), FailureCause.network);
  });

  test('a media extension still resolves when the probe cannot connect',
      () async {
    final inspector = inspectorThat(
      (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'no route to host',
      ),
    );
    final item = await inspector.inspectDirectUrl(
      'https://example.test/clip.mp4',
      english,
    );
    expect(item.formats.first.container, 'mp4');
    expect(item.formats.first.isAudio, isFalse);
  });

  test('a direct media link resolves with its size', () async {
    final inspector = inspectorThat(
      (_) => body(200, contentType: 'video/mp4', length: 2048),
    );
    final item = await inspector.inspectDirectUrl(
      'https://example.test/clip.mp4',
      english,
    );
    expect(item.title, 'clip');
    expect(item.formats.first.container, 'mp4');
    expect(item.formats.first.sizeBytes, 2048);
    expect(item.formats.map((f) => f.container), contains('m4a'));
  });

  test('an Arabic phone gets Arabic labels, not the English ones', () async {
    final inspector = inspectorThat(
      (_) => body(200, contentType: 'video/mp4', length: 2048),
    );
    final item = await inspector.inspectDirectUrl(
      'https://example.test/clip.mp4',
      arabic,
    );
    final labels = item.formats.map((f) => f.label).toList();
    expect(item.sourceName, arabic.directLinkDetected);
    expect(labels, contains(arabic.extractAudioM4a));
    for (final label in labels) {
      expect(
        label.contains('Extract Audio') || label.contains('Video'),
        isFalse,
        reason: 'English label leaked into Arabic: $label',
      );
    }
    // The container stays Latin, wrapped so it reads correctly inside Arabic.
    expect(labels.first, contains('MP4'));
  });

  test('a link the host says is gone is an expired link, not a mystery',
      () async {
    for (final status in [403, 404, 410]) {
      final inspector = inspectorThat((_) => body(status));
      Object? thrown;
      try {
        await inspector.inspectDirectUrl('https://example.test/watch', english);
      } catch (e) {
        thrown = e;
      }
      expect(causeOf(thrown!), FailureCause.linkExpired, reason: 'status $status');
    }
  });

  test('a script suffix does not hide a network failure', () async {
    final inspector = inspectorThat(
      (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'no route to host',
      ),
    );
    Object? thrown;
    try {
      await inspector.inspectDirectUrl(
        'https://example.test/download.php?id=7',
        english,
      );
    } catch (e) {
      thrown = e;
    }
    expect(causeOf(thrown!), FailureCause.network);
  });
}
