class MediaFormatOption {
  const MediaFormatOption({
    required this.id,
    required this.label,
    required this.container,
    required this.isAudio,
    required this.requiresAudioExtraction,
    this.isImage = false,
    required this.url,
    this.sizeBytes,
    this.sizeApproximate = false,
    this.qualityBadge,
    this.headers = const {},
    this.height = 0,
    this.hasAudio = true,
    this.audioUrl = '',
    this.audioMime = '',
    this.audioExtension = '',
    this.audioHeaders = const {},
  });

  final String id;
  final String label;
  final String container;
  final bool isAudio;
  final bool requiresAudioExtraction;

  /// A photo post, not a stream: it saves as an image and opens as a preview.
  final bool isImage;
  final String url;
  final int? sizeBytes;

  /// True when [sizeBytes] was worked out from the stream's own numbers rather
  /// than stated by the site, so the picker shows it as an estimate.
  final bool sizeApproximate;
  final String? qualityBadge;

  /// Request headers the site needs for the file itself (Referer, User-Agent).
  final Map<String, String> headers;

  /// Pixel height for a video option, 0 when unknown. The picker groups by it.
  final int height;

  /// False for a video stream that carries no audio track.
  final bool hasAudio;

  /// The audio stream to join onto this video-only option, empty when the
  /// extractor found none that can be muxed with it.
  final String audioUrl;
  final String audioMime;
  final String audioExtension;

  bool get hasAudioPair => audioUrl.isNotEmpty;

  /// Headers the audio request needs. A pair whose video request has headers
  /// and whose audio request has none is refused by the engine.
  final Map<String, String> audioHeaders;

  MediaFormatOption copyWith({
    String? id,
    String? label,
    String? container,
    bool? isAudio,
    bool? requiresAudioExtraction,
    bool? isImage,
    String? url,
    int? sizeBytes,
    bool? sizeApproximate,
    String? qualityBadge,
    Map<String, String>? headers,
    int? height,
    bool? hasAudio,
    String? audioUrl,
    String? audioMime,
    String? audioExtension,
    Map<String, String>? audioHeaders,
  }) {
    return MediaFormatOption(
      id: id ?? this.id,
      label: label ?? this.label,
      container: container ?? this.container,
      isAudio: isAudio ?? this.isAudio,
      requiresAudioExtraction:
          requiresAudioExtraction ?? this.requiresAudioExtraction,
      isImage: isImage ?? this.isImage,
      url: url ?? this.url,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      sizeApproximate: sizeApproximate ?? this.sizeApproximate,
      qualityBadge: qualityBadge ?? this.qualityBadge,
      height: height ?? this.height,
      hasAudio: hasAudio ?? this.hasAudio,
      audioUrl: audioUrl ?? this.audioUrl,
      audioMime: audioMime ?? this.audioMime,
      audioExtension: audioExtension ?? this.audioExtension,
      headers: headers ?? this.headers,
      audioHeaders: audioHeaders ?? this.audioHeaders,
    );
  }
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    required this.author,
    required this.thumbnailUrl,
    this.durationSeconds,
    required this.sourceName,
    this.pageUrl,
    this.previewStreamUrl,
    this.formats = const [],
  });

  final String id;
  final String title;
  final String author;
  final String thumbnailUrl;
  final int? durationSeconds;
  final String sourceName;
  final String? pageUrl;
  final String? previewStreamUrl;
  final List<MediaFormatOption> formats;

  bool get isAudioOnly =>
      formats.isNotEmpty && formats.every((f) => f.isAudio);

  MediaItem copyWith({
    String? id,
    String? title,
    String? author,
    String? thumbnailUrl,
    int? durationSeconds,
    String? sourceName,
    String? pageUrl,
    String? previewStreamUrl,
    List<MediaFormatOption>? formats,
  }) {
    return MediaItem(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      sourceName: sourceName ?? this.sourceName,
      pageUrl: pageUrl ?? this.pageUrl,
      previewStreamUrl: previewStreamUrl ?? this.previewStreamUrl,
      formats: formats ?? this.formats,
    );
  }
}
