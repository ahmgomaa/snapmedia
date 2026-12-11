import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'curated_catalog.dart';
import '../models/media_item.dart';
import 'restricted_domain_policy.dart';

class OpenMediaApiService {
  OpenMediaApiService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                followRedirects: true,
              ),
            );

  final Dio _dio;

  static const String _wikimediaUserAgent =
      'SnapMediaApp/1.0 (Open Media Android Client)';

  Future<List<MediaItem>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return CuratedCatalog.items;
    }

    final localMatches = CuratedCatalog.search(trimmed);

    final results = await Future.wait([
      _searchInternetArchive(trimmed),
      _searchWikimedia(trimmed),
    ]);

    final combined = <MediaItem>[
      ...localMatches,
      ...results[0],
      ...results[1],
    ];

    final seen = <String>{};
    final deduped = <MediaItem>[];
    for (final item in combined) {
      if (seen.add('${item.sourceName}:${item.id}')) {
        deduped.add(item);
      }
    }
    return deduped;
  }

  Future<List<MediaItem>> _searchInternetArchive(String query) async {
    try {
      final sanitized = query.replaceAll('"', '').trim();
      final qParam = '($sanitized) AND mediatype:(movies OR audio)';
      final response = await _dio.get<Map<String, dynamic>>(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': qParam,
          'fl[]': ['identifier', 'title', 'creator', 'mediatype', 'item_size'],
          'sort[]': 'downloads desc',
          'rows': 12,
          'page': 1,
          'output': 'json',
        },
      );

      final docs =
          (response.data?['response']?['docs'] as List<dynamic>?) ?? [];
      final items = <MediaItem>[];
      for (final rawDoc in docs) {
        if (rawDoc is Map<String, dynamic>) {
          final parsed = parseArchiveSearchDoc(rawDoc);
          if (parsed != null) items.add(parsed);
        }
      }
      return items;
    } catch (_) {
      return [];
    }
  }

  Future<List<MediaItem>> _searchWikimedia(String query) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://commons.wikimedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'generator': 'search',
          'gsrsearch': 'filetype:video|audio $query',
          'gsrnamespace': 6,
          'gsrlimit': 8,
          'prop': 'imageinfo',
          'iiprop': 'url|size|mime',
          'iiurlwidth': 480,
          'format': 'json',
        },
        options: Options(headers: {'User-Agent': _wikimediaUserAgent}),
      );
      if (response.data == null) return [];
      return parseWikimediaResponse(response.data!);
    } catch (_) {
      return [];
    }
  }

  Future<MediaItem> resolveFormats(MediaItem item) async {
    if (item.formats.isNotEmpty) return item;
    if (item.sourceName != 'Archive.org') return item;

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://archive.org/metadata/${Uri.encodeComponent(item.id)}',
      );
      final files = (response.data?['files'] as List<dynamic>?) ?? [];
      final formats = parseArchiveMetadataFiles(item.id, files);
      final durationSeconds = extractArchiveDurationSeconds(files);
      final preview = formats.isNotEmpty
          ? (formats
                  .where((f) => f.container == 'mp4' && !f.requiresAudioExtraction)
                  .firstOrNull
                  ?.url ??
              formats.first.url)
          : item.previewStreamUrl;

      return item.copyWith(
        formats: formats,
        durationSeconds: durationSeconds ?? item.durationSeconds,
        previewStreamUrl: preview,
      );
    } catch (_) {
      return item;
    }
  }

  Future<MediaItem> inspectDirectUrl(String rawUrl) async {
    var trimmed = rawUrl.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }

    if (RestrictedDomainPolicy.isRestrictedUrl(trimmed)) {
      throw const RestrictedUrlException(
        RestrictedDomainPolicy.restrictionMessage,
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('Please enter a valid http/https media URL');
    }

    String contentType = '';
    int? contentLength;

    try {
      final headResp = await _dio.head<dynamic>(
        trimmed,
        options: Options(
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (headResp.statusCode != null &&
          headResp.statusCode! >= 200 &&
          headResp.statusCode! < 400) {
        contentType =
            headResp.headers.value('content-type')?.toLowerCase() ?? '';
        contentLength =
            int.tryParse(headResp.headers.value('content-length') ?? '');
      } else {
        final rangeResp = await _dio.get<dynamic>(
          trimmed,
          options: Options(
            headers: {'Range': 'bytes=0-0'},
            responseType: ResponseType.bytes,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        contentType =
            rangeResp.headers.value('content-type')?.toLowerCase() ?? '';
        final contentRange = rangeResp.headers.value('content-range') ?? '';
        final slashIdx = contentRange.lastIndexOf('/');
        if (slashIdx != -1) {
          contentLength = int.tryParse(contentRange.substring(slashIdx + 1));
        }
        contentLength ??=
            int.tryParse(rangeResp.headers.value('content-length') ?? '');
      }
    } catch (_) {
      // Fall back to extension inspection if HEAD/Range fails on permissive server.
    }

    final pathLower = uri.path.toLowerCase();
    var ext = p.extension(pathLower).replaceFirst('.', '');
    if (ext.isEmpty) {
      if (contentType.contains('audio/mpeg') || contentType.contains('mp3')) {
        ext = 'mp3';
      } else if (contentType.contains('audio/mp4') ||
          contentType.contains('m4a')) {
        ext = 'm4a';
      } else if (contentType.contains('audio/ogg')) {
        ext = 'ogg';
      } else if (contentType.contains('video/webm')) {
        ext = 'webm';
      } else if (contentType.contains('video/')) {
        ext = 'mp4';
      }
    }

    final isAudio = contentType.startsWith('audio/') ||
        ['mp3', 'm4a', 'aac', 'ogg', 'wav', 'flac'].contains(ext);
    final isVideo = contentType.startsWith('video/') ||
        ['mp4', 'webm', 'ogv'].contains(ext);

    if (!isAudio && !isVideo) {
      throw const FormatException(
        'URL does not appear to point directly to a downloadable video or audio file. Open it in the Browser tab instead.',
      );
    }

    final container = ext.isEmpty ? (isAudio ? 'mp3' : 'mp4') : ext;
    final rawName =
        uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.host;
    final cleanTitle = Uri.decodeComponent(rawName)
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .replaceAll('_', ' ')
        .trim();

    final formats = <MediaFormatOption>[
      MediaFormatOption(
        id: 'direct_primary',
        label: isAudio
            ? '${container.toUpperCase()} Audio'
            : '${container.toUpperCase()} Video',
        container: container,
        isAudio: isAudio,
        requiresAudioExtraction: false,
        url: trimmed,
        sizeBytes: contentLength,
        qualityBadge: isAudio ? 'HQ' : 'DIRECT',
      ),
    ];

    if (container == 'mp4') {
      formats.add(
        MediaFormatOption(
          id: 'direct_extract_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: trimmed,
          sizeBytes: contentLength != null ? (contentLength * 0.14).round() : null,
          qualityBadge: 'AUDIO',
        ),
      );
    }

    return MediaItem(
      id: 'direct_${trimmed.hashCode}',
      title: cleanTitle.isEmpty ? 'Direct Media Stream' : cleanTitle,
      author: uri.host,
      thumbnailUrl: '',
      category: isAudio ? 'Music' : 'For You',
      sourceName: 'Direct URL',
      pageUrl: trimmed,
      previewStreamUrl: trimmed,
      formats: formats,
    );
  }

  static MediaItem? parseArchiveSearchDoc(Map<String, dynamic> doc) {
    final identifier = doc['identifier']?.toString().trim() ?? '';
    if (identifier.isEmpty) return null;

    final rawTitle = doc['title'];
    final title = rawTitle is List
        ? rawTitle.firstOrNull?.toString() ?? identifier
        : (rawTitle?.toString().trim().isNotEmpty == true
            ? rawTitle.toString().trim()
            : identifier);

    final rawCreator = doc['creator'];
    final author = rawCreator is List
        ? rawCreator.firstOrNull?.toString() ?? 'Internet Archive'
        : (rawCreator?.toString().trim().isNotEmpty == true
            ? rawCreator.toString().trim()
            : 'Internet Archive');

    final mediatype = doc['mediatype']?.toString().toLowerCase() ?? 'movies';
    final category = mediatype == 'audio' ? 'Music' : 'Trending';

    return MediaItem(
      id: identifier,
      title: title,
      author: author,
      thumbnailUrl: 'https://archive.org/services/img/$identifier',
      category: category,
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/$identifier',
      formats: const [],
    );
  }

  static int? extractArchiveDurationSeconds(List<dynamic> files) {
    for (final raw in files) {
      if (raw is! Map<String, dynamic>) continue;
      final name = raw['name']?.toString().toLowerCase() ?? '';
      if (!name.endsWith('.mp4') &&
          !name.endsWith('.mp3') &&
          !name.endsWith('.ogg') &&
          !name.endsWith('.ogv')) {
        continue;
      }
      final parsed = _parseLengthToSeconds(raw['length']?.toString());
      if (parsed != null && parsed > 0) return parsed;
    }
    return null;
  }

  static int? _parseLengthToSeconds(String? rawLength) {
    if (rawLength == null || rawLength.trim().isEmpty) return null;
    final trimmed = rawLength.trim();
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null) return asDouble.round();

    final parts = trimmed.split(':');
    if (parts.length == 2) {
      final mins = int.tryParse(parts[0]) ?? 0;
      final secs = double.tryParse(parts[1])?.round() ?? 0;
      return mins * 60 + secs;
    }
    if (parts.length == 3) {
      final hrs = int.tryParse(parts[0]) ?? 0;
      final mins = int.tryParse(parts[1]) ?? 0;
      final secs = double.tryParse(parts[2])?.round() ?? 0;
      return hrs * 3600 + mins * 60 + secs;
    }
    return null;
  }

  static List<MediaFormatOption> parseArchiveMetadataFiles(
    String identifier,
    List<dynamic> files,
  ) {
    const allowedExts = {
      'mp4',
      'webm',
      'ogv',
      'mp3',
      'm4a',
      'ogg',
      'flac',
      'wav',
    };

    final options = <MediaFormatOption>[];
    MediaFormatOption? smallestMp4;

    for (final raw in files) {
      if (raw is! Map<String, dynamic>) continue;
      final name = raw['name']?.toString() ?? '';
      if (name.isEmpty) continue;

      final lower = name.toLowerCase();
      if (lower.contains('_ia_thumb') ||
          lower.endsWith('.xml') ||
          lower.endsWith('.sqlite') ||
          lower.endsWith('.torrent')) {
        continue;
      }

      final dotIdx = lower.lastIndexOf('.');
      if (dotIdx == -1 || dotIdx == lower.length - 1) continue;
      final ext = lower.substring(dotIdx + 1);
      if (!allowedExts.contains(ext)) continue;

      final sizeBytes = int.tryParse(raw['size']?.toString() ?? '');
      final height = int.tryParse(raw['height']?.toString() ?? '');
      final formatLabelRaw = raw['format']?.toString() ?? ext.toUpperCase();
      final isAudio = ['mp3', 'm4a', 'ogg', 'flac', 'wav'].contains(ext);

      final encodedPath = name.split('/').map(Uri.encodeComponent).join('/');
      final downloadUrl = 'https://archive.org/download/$identifier/$encodedPath';

      String label;
      String? badge;
      if (isAudio) {
        label = formatLabelRaw.contains('64K')
            ? '${ext.toUpperCase()} 64K'
            : '${ext.toUpperCase()} Audio';
        badge = formatLabelRaw.contains('64K') ? 'FAST' : 'HQ';
      } else {
        if (height != null && height >= 720) {
          label = '${height}p HD (${ext.toUpperCase()})';
          badge = 'HD';
        } else if (height != null && height > 0) {
          label = '${height}p (${ext.toUpperCase()})';
          badge = height >= 480 ? 'SD' : 'FAST';
        } else {
          label = '${ext.toUpperCase()} Video';
          badge = 'VIDEO';
        }
      }

      final option = MediaFormatOption(
        id: 'ia_${options.length}_$ext',
        label: label,
        container: ext,
        isAudio: isAudio,
        requiresAudioExtraction: false,
        url: downloadUrl,
        sizeBytes: sizeBytes,
        qualityBadge: badge,
      );
      options.add(option);

      if (ext == 'mp4') {
        if (smallestMp4 == null ||
            ((sizeBytes ?? 1 << 60) < (smallestMp4.sizeBytes ?? 1 << 60))) {
          smallestMp4 = option;
        }
      }
    }

    if (smallestMp4 != null &&
        !options.any((o) => o.container == 'm4a')) {
      final estAudioSize = smallestMp4.sizeBytes != null
          ? (smallestMp4.sizeBytes! * 0.14).round()
          : null;
      options.insert(
        0,
        MediaFormatOption(
          id: 'ia_extract_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: smallestMp4.url,
          sizeBytes: estAudioSize,
          qualityBadge: 'M4A',
        ),
      );
    }

    return options.take(12).toList();
  }

  static List<MediaItem> parseWikimediaResponse(Map<String, dynamic> data) {
    final pages = data['query']?['pages'];
    if (pages is! Map<String, dynamic>) return [];

    final items = <MediaItem>[];
    for (final entry in pages.entries) {
      final page = entry.value;
      if (page is! Map<String, dynamic>) continue;

      final titleRaw = page['title']?.toString() ?? '';
      final cleanTitle = titleRaw
          .replaceFirst(RegExp(r'^File:', caseSensitive: false), '')
          .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
          .replaceAll('_', ' ')
          .trim();

      final imageInfoList = page['imageinfo'] as List<dynamic>?;
      if (imageInfoList == null || imageInfoList.isEmpty) continue;
      final info = imageInfoList.first;
      if (info is! Map<String, dynamic>) continue;

      final url = info['url']?.toString() ?? '';
      if (url.isEmpty) continue;

      final mime = info['mime']?.toString().toLowerCase() ?? '';
      final sizeBytes = int.tryParse(info['size']?.toString() ?? '');
      final width = int.tryParse(info['width']?.toString() ?? '');
      final height = int.tryParse(info['height']?.toString() ?? '');
      final thumbUrl = info['thumburl']?.toString() ?? '';
      final isAudio = mime.startsWith('audio/');
      final ext = _extensionFromMimeOrUrl(mime, url);

      final resLabel = (width != null && height != null && height > 0)
          ? '${height}p ${ext.toUpperCase()}'
          : ext.toUpperCase();

      items.add(
        MediaItem(
          id: 'wm_${entry.key}',
          title: cleanTitle.isEmpty ? 'Wikimedia Media' : cleanTitle,
          author: 'Wikimedia Commons',
          thumbnailUrl: thumbUrl,
          category: isAudio ? 'Music' : 'Nature & HD',
          sourceName: 'Wikimedia',
          pageUrl:
              'https://commons.wikimedia.org/wiki/${Uri.encodeComponent(titleRaw)}',
          previewStreamUrl: url,
          formats: [
            MediaFormatOption(
              id: 'wm_orig',
              label: isAudio ? '$resLabel Audio' : resLabel,
              container: ext,
              isAudio: isAudio,
              requiresAudioExtraction: false,
              url: url,
              sizeBytes: sizeBytes,
              qualityBadge: (height != null && height >= 720)
                  ? 'HD'
                  : (isAudio ? 'HQ' : 'OPEN'),
            ),
          ],
        ),
      );
    }
    return items;
  }

  static String _extensionFromMimeOrUrl(String mime, String url) {
    if (mime.contains('mp4')) return 'mp4';
    if (mime.contains('webm')) return 'webm';
    if (mime.contains('mpeg') || mime.contains('mp3')) return 'mp3';
    if (mime.contains('ogg')) return mime.startsWith('audio/') ? 'ogg' : 'ogv';
    if (mime.contains('flac')) return 'flac';
    if (mime.contains('wav')) return 'wav';
    final uri = Uri.tryParse(url);
    final ext = uri != null ? p.extension(uri.path).replaceFirst('.', '') : '';
    return ext.isEmpty ? 'webm' : ext.toLowerCase();
  }
}
