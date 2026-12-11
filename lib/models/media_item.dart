class MediaFormatOption {
  const MediaFormatOption({
    required this.id,
    required this.label,
    required this.container,
    required this.isAudio,
    required this.requiresAudioExtraction,
    required this.url,
    this.sizeBytes,
    this.qualityBadge,
  });

  final String id;
  final String label;
  final String container;
  final bool isAudio;
  final bool requiresAudioExtraction;
  final String url;
  final int? sizeBytes;
  final String? qualityBadge;

  MediaFormatOption copyWith({
    String? id,
    String? label,
    String? container,
    bool? isAudio,
    bool? requiresAudioExtraction,
    String? url,
    int? sizeBytes,
    String? qualityBadge,
  }) {
    return MediaFormatOption(
      id: id ?? this.id,
      label: label ?? this.label,
      container: container ?? this.container,
      isAudio: isAudio ?? this.isAudio,
      requiresAudioExtraction:
          requiresAudioExtraction ?? this.requiresAudioExtraction,
      url: url ?? this.url,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      qualityBadge: qualityBadge ?? this.qualityBadge,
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
    required this.category,
    required this.sourceName,
    this.pageUrl,
    this.previewStreamUrl,
    this.formats = const [],
    this.viewCount,
  });

  final String id;
  final String title;
  final String author;
  final String thumbnailUrl;
  final int? durationSeconds;
  final String category;
  final String sourceName;
  final String? pageUrl;
  final String? previewStreamUrl;
  final List<MediaFormatOption> formats;
  final int? viewCount;

  bool get isAudioOnly =>
      formats.isNotEmpty && formats.every((f) => f.isAudio);

  MediaItem copyWith({
    String? id,
    String? title,
    String? author,
    String? thumbnailUrl,
    int? durationSeconds,
    String? category,
    String? sourceName,
    String? pageUrl,
    String? previewStreamUrl,
    List<MediaFormatOption>? formats,
    int? viewCount,
  }) {
    return MediaItem(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      category: category ?? this.category,
      sourceName: sourceName ?? this.sourceName,
      pageUrl: pageUrl ?? this.pageUrl,
      previewStreamUrl: previewStreamUrl ?? this.previewStreamUrl,
      formats: formats ?? this.formats,
      viewCount: viewCount ?? this.viewCount,
    );
  }
}
