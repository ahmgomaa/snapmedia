import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/download_task.dart';
import '../models/media_item.dart';
import '../utils/media_title.dart';

/// One downloadable choice reported by a site extractor.
class ExtractorFormat {
  const ExtractorFormat({
    required this.label,
    required this.url,
    required this.container,
    required this.isAudio,
    required this.isImage,
    required this.quality,
    required this.sizeBytes,
    this.sizeApproximate = false,
    required this.headers,
    this.height = 0,
    this.hasAudio = true,
    this.audioUrl = '',
    this.audioMime = '',
    this.audioExtension = '',
    this.audioHeaders = const {},
  });

  final String label;
  final String url;
  final String container;
  final bool isAudio;
  final bool isImage;
  final String quality;
  final int sizeBytes;

  /// True when the site did not state the size and the engine worked it out
  /// from the stream's own numbers, so the picker marks it as an estimate.
  final bool sizeApproximate;
  final Map<String, String> headers;

  /// Pixel height of a video format, 0 when the site did not say.
  final int height;

  /// False for a DASH video stream with no audio track of its own.
  final bool hasAudio;

  /// The audio stream to join onto this video-only format, chosen by the
  /// extractor because it knows which codecs the muxer can take. Empty when
  /// there is no pair, which is the extractor saying "hide this row".
  final String audioUrl;
  final String audioMime;
  final String audioExtension;

  bool get hasAudioPair => audioUrl.isNotEmpty;

  /// Headers the audio request needs, the same client and Referer as the video.
  final Map<String, String> audioHeaders;

  static Map<String, String> _stringMap(Object? raw) {
    final out = <String, String>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        out['$key'] = '$value';
      });
    }
    return out;
  }

  factory ExtractorFormat.fromMap(Map<dynamic, dynamic> map) {
    final headers = _stringMap(map['headers']);
    return ExtractorFormat(
      label: '${map['label'] ?? ''}',
      url: '${map['url'] ?? ''}',
      container: '${map['container'] ?? 'mp4'}',
      isAudio: '${map['kind'] ?? ''}' == 'audio',
      isImage: '${map['kind'] ?? ''}' == 'image',
      quality: '${map['quality'] ?? ''}',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      sizeApproximate: map['sizeApproximate'] == true,
      headers: headers,
      height: (map['height'] as num?)?.toInt() ?? 0,
      hasAudio: map['hasAudio'] != false,
      audioUrl: '${map['audioUrl'] ?? ''}',
      audioMime: '${map['audioMime'] ?? ''}',
      audioExtension: '${map['audioExtension'] ?? ''}',
      audioHeaders: _stringMap(map['audioHeaders']),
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
      throw ExtractorException(_friendly(error.message), code: error.code);
    } on MissingPluginException {
      throw const ExtractorException(
        'The extractor is not available in this build.',
      );
    }
  }

  /// What the engine itself downloaded: the share target and the native
  /// engine publish finished files into the public Download/SnapMedia folder
  /// and record them in its history. Nothing else in the app can see those
  /// files, so My Files reads them here and lists them beside its own.
  ///
  /// Only finished entries with a file on disk come back, newest first, mapped
  /// into the same [DownloadTask] the rest of the screen already understands.
  Future<List<DownloadTask>> recentDownloads() async {
    try {
      final raw = await _channel.invokeMethod<String>('recentDownloads');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final tasks = <DownloadTask>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final task = downloadTaskFromEngineEntry(entry);
        if (task != null) tasks.add(task);
      }
      tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return tasks;
    } catch (_) {
      // A build without the engine, or a platform with no channel, simply has
      // no engine downloads to show.
      return const [];
    }
  }

  static String _friendly(String? message) {
    final text = (message ?? '').trim();
    if (text.isEmpty) return 'Could not read that link.';
    return text;
  }
}

/// One engine history entry as the app's own model, or null when it is not a
/// finished file on disk. Kept here rather than in the screen so the mapping
/// from the engine's record is testable on its own.
DownloadTask? downloadTaskFromEngineEntry(Map<dynamic, dynamic> entry) {
  String text(String key) => '${entry[key] ?? ''}'.trim();

  if (text('status') != 'done') return null;
  final path = text('path');
  if (path.isEmpty) return null;

  final mime = text('mime').toLowerCase();
  final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
  final container = extension.isNotEmpty ? extension : _subtypeOf(mime);
  final size = _intOf(entry['sizeBytes']) > 0
      ? _intOf(entry['sizeBytes'])
      : _intOf(entry['totalBytes']);
  final finishedAt = _intOf(entry['finishedAt']);
  final createdAt = _intOf(entry['createdAt']);
  final id = text('id');

  return DownloadTask(
    id: id.isEmpty ? path : id,
    mediaTitle: text('title').isEmpty ? p.basenameWithoutExtension(path) : text('title'),
    thumbnailUrl: '',
    sourceName: _hostOf(text('pageUrl')),
    formatLabel: container.isEmpty ? 'file' : container.toUpperCase(),
    container: container.isEmpty ? 'bin' : container,
    isAudio: mime.startsWith('audio/'),
    isImage: mime.startsWith('image/'),
    requiresAudioExtraction: false,
    url: text('url'),
    savePath: path,
    status: DownloadStatus.completed,
    downloadedBytes: size,
    totalBytes: size,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      finishedAt > 0 ? finishedAt : createdAt,
    ),
  );
}

int _intOf(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

String _subtypeOf(String mime) {
  final slash = mime.indexOf('/');
  if (slash < 0 || slash == mime.length - 1) return '';
  return mime.substring(slash + 1).split('+').first;
}

String _hostOf(String pageUrl) {
  final uri = Uri.tryParse(pageUrl);
  final host = uri?.host ?? '';
  return host.isEmpty ? 'SnapMedia' : host;
}

class ExtractorException implements Exception {
  const ExtractorException(this.message, {this.code});

  final String message;

  /// The native error code, for example `NO_EXTRACTOR` when the link is not a
  /// single video the site extractor can read.
  final String? code;

  @override
  String toString() => message;
}

/// One site the on-device extractors answer for.
class ExtractorSite {
  const ExtractorSite({required this.name, required this.hosts});

  /// What to call the site in the UI, e.g. `YouTube`.
  final String name;

  /// Hosts the extractor claims. A subdomain of any of these matches too, so
  /// `youtube.com` also covers `m.` and `music.`.
  final List<String> hosts;
}

/// The sites whose pages cannot be read with an HTML5 scan, because they play
/// through MSE and never expose a `video` element with a source.
class ExtractorSites {
  ExtractorSites._();

  static const List<ExtractorSite> all = [
    ExtractorSite(name: 'YouTube', hosts: ['youtube.com', 'youtu.be']),
    ExtractorSite(name: 'TikTok', hosts: ['tiktok.com']),
    ExtractorSite(name: 'X', hosts: ['x.com', 'twitter.com']),
    ExtractorSite(
      name: 'Facebook',
      hosts: ['facebook.com', 'fb.watch', 'fb.me'],
    ),
    ExtractorSite(
      name: 'Instagram',
      hosts: ['instagram.com', 'instagr.am'],
    ),
  ];

  /// The site whose extractor answers for [url], or null for an ordinary page.
  static ExtractorSite? match(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return null;
    for (final site in all) {
      for (final candidate in site.hosts) {
        if (host == candidate || host.endsWith('.$candidate')) {
          return site;
        }
      }
    }
    return null;
  }
}

extension ExtractorResultMedia on ExtractorResult {
  /// The item the format sheet takes, or null when the extractor returned no
  /// usable format. [siteName] labels the site when the result does not.
  MediaItem? toMediaItem({required String siteName, required String url}) {
    final formats = <MediaFormatOption>[];
    for (var i = 0; i < this.formats.length; i++) {
      final format = this.formats[i];
      if (format.url.isEmpty) continue;
      formats.add(
        MediaFormatOption(
          id: 'site_${i}_${format.container}',
          label: format.label.isEmpty
              ? format.container.toUpperCase()
              : format.label,
          container: format.container.isEmpty ? 'mp4' : format.container,
          isAudio: format.isAudio,
          requiresAudioExtraction: false,
          url: format.url,
          sizeBytes: format.sizeBytes > 0 ? format.sizeBytes : null,
          sizeApproximate: format.sizeApproximate,
          qualityBadge: format.quality.isEmpty ? null : format.quality,
          headers: format.headers,
          audioUrl: format.audioUrl,
          audioMime: format.audioMime,
          audioExtension: format.audioExtension,
          audioHeaders: format.audioHeaders,
          // Without these the picker cannot group by resolution and treats a
          // silent DASH stream as if it had sound.
          height: format.height,
          hasAudio: format.hasAudio,
          isImage: format.isImage,
        ),
      );
    }
    if (formats.isEmpty) return null;

    return MediaItem(
      id: 'site_${url.hashCode}',
      // The site's own title is often the post itself (X hands back the caption
      // with a t.co link in it), so the row gets a cleaned title instead.
      title: mediaDisplayTitle(
        site: site.isEmpty ? siteName : site,
        author: author,
        rawTitle: title,
      ),
      author: author.isEmpty ? siteName : author,
      thumbnailUrl: thumbnailUrl,
      durationSeconds: durationSeconds > 0 ? durationSeconds : null,
      sourceName: site.isEmpty ? siteName : site,
      pageUrl: url,
      previewStreamUrl: formats.first.url,
      formats: formats,
    );
  }
}
