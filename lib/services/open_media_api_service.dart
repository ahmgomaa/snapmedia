import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import '../models/media_item.dart';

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

  Future<MediaItem> inspectDirectUrl(String rawUrl) async {
    var trimmed = rawUrl.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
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
      sourceName: 'Direct URL',
      pageUrl: trimmed,
      previewStreamUrl: trimmed,
      formats: formats,
    );
  }
}
