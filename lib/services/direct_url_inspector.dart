import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_localizations.dart';
import '../models/failure_cause.dart';
import '../models/media_item.dart';
import '../widgets/text_isolation.dart';

class DirectUrlInspector {
  DirectUrlInspector({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                followRedirects: true,
              ),
            );

  final Dio _dio;

  /// [l10n] is the strings the item is built with, so a direct link never
  /// shows an English label on an Arabic phone.
  Future<MediaItem> inspectDirectUrl(
    String rawUrl,
    AppLocalizations l10n,
  ) async {
    var trimmed = rawUrl.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      throw const CauseFailure(FailureCause.unknownLink);
    }

    String contentType = '';
    int? contentLength;
    // Why the HEAD/Range probe failed, when it did: a request that never got
    // an answer is the network's fault, not a link the app cannot read.
    FailureCause? probeFailure;
    // The probe accepts every status below 500 so a permissive host still
    // answers, which means a 403/404/410 comes back as a response rather than
    // an exception; it still says the link it was given is dead.
    int? probeStatus;

    try {
      final headResp = await _dio.head<dynamic>(
        trimmed,
        options: Options(
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      probeStatus = headResp.statusCode;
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
        probeStatus = rangeResp.statusCode ?? probeStatus;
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
    } on DioException catch (e) {
      probeFailure = classifyDownloadFailure(e);
    } catch (_) {
      // Fall back to extension inspection if HEAD/Range fails on permissive server.
    }
    if (probeFailure == null &&
        (probeStatus == 403 || probeStatus == 404 || probeStatus == 410)) {
      probeFailure = FailureCause.linkExpired;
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
      // Nothing here says this is media: no media extension, and no media
      // content type. When the probe failed, the cause is why it failed; a
      // suffix the app does not know (a .php endpoint, say) is no evidence
      // that the link is unreadable, because the host never answered.
      if (probeFailure != null) {
        throw CauseFailure(probeFailure);
      }
      throw const CauseFailure(FailureCause.unknownLink);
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
            ? l10n.detectedAudio(isolateLtr(container.toUpperCase()))
            : l10n.detectedVideo(isolateLtr(container.toUpperCase())),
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
          label: l10n.extractAudioM4a,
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
      title: cleanTitle.isEmpty ? l10n.directLinkDetected : cleanTitle,
      author: uri.host,
      thumbnailUrl: '',
      sourceName: l10n.directLinkDetected,
      pageUrl: trimmed,
      previewStreamUrl: trimmed,
      formats: formats,
    );
  }
}
