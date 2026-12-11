import 'package:flutter/services.dart';

/// One downloadable choice reported by a site extractor.
class ExtractorFormat {
  const ExtractorFormat({
    required this.label,
    required this.url,
    required this.container,
    required this.mime,
    required this.isAudio,
    required this.quality,
    required this.sizeBytes,
    required this.bitrateKbps,
    required this.headers,
  });

  final String label;
  final String url;
  final String container;
  final String mime;
  final bool isAudio;
  final String quality;
  final int sizeBytes;
  final int bitrateKbps;
  final Map<String, String> headers;

  factory ExtractorFormat.fromMap(Map<dynamic, dynamic> map) {
    final headers = <String, String>{};
    final raw = map['headers'];
    if (raw is Map) {
      raw.forEach((key, value) {
        headers['$key'] = '$value';
      });
    }
    return ExtractorFormat(
      label: '${map['label'] ?? ''}',
      url: '${map['url'] ?? ''}',
      container: '${map['container'] ?? 'mp4'}',
      mime: '${map['mime'] ?? ''}',
      isAudio: '${map['kind'] ?? ''}' == 'audio',
      quality: '${map['quality'] ?? ''}',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      bitrateKbps: (map['bitrateKbps'] as num?)?.toInt() ?? 0,
      headers: headers,
    );
  }
}

/// What one site extractor found for a link.
class ExtractorResult {
  const ExtractorResult({
    required this.title,
    required this.author,
    required this.thumbnailUrl,
    required this.site,
    required this.logLine,
    required this.formats,
    this.durationSeconds = 0,
  });

  final String title;
  final String author;
  final String thumbnailUrl;
  final String site;
  final String logLine;
  final List<ExtractorFormat> formats;

  /// Item length in seconds, 0 when the site did not report one.
  final int durationSeconds;

  factory ExtractorResult.fromMap(Map<dynamic, dynamic> map) {
    final formats = <ExtractorFormat>[];
    final raw = map['formats'];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          formats.add(ExtractorFormat.fromMap(entry));
        }
      }
    }
    return ExtractorResult(
      title: '${map['title'] ?? ''}',
      author: '${map['author'] ?? ''}',
      thumbnailUrl: '${map['thumbnailUrl'] ?? ''}',
      site: '${map['site'] ?? ''}',
      logLine: '${map['logLine'] ?? ''}',
      formats: formats,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Bridge to the on-device site extractors (one class per site on the native side).
class ExtractorService {
  static const MethodChannel _channel =
      MethodChannel('com.snapmedia.app/extractor');

  /// Resolves a link. Throws [ExtractorException] with a one-line message on failure.
  Future<ExtractorResult> resolve(String url) async {
    try {
      final result = await _channel.invokeMapMethod<dynamic, dynamic>(
        'resolve',
        <String, dynamic>{'url': url},
      );
      if (result == null) {
        throw const ExtractorException('Could not read that link.');
      }
      final parsed = ExtractorResult.fromMap(result);
      if (parsed.formats.isEmpty) {
        throw const ExtractorException('No downloadable format on that link.');
      }
      return parsed;
    } on PlatformException catch (error) {
      throw ExtractorException(_friendly(error.message));
    } on MissingPluginException {
      throw const ExtractorException(
        'The extractor is not available in this build.',
      );
    }
  }

  static String _friendly(String? message) {
    final text = (message ?? '').trim();
    if (text.isEmpty) return 'Could not read that link.';
    return text;
  }
}

class ExtractorException implements Exception {
  const ExtractorException(this.message);
  final String message;

  @override
  String toString() => message;
}
