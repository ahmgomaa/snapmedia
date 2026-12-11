enum DownloadStatus {
  queued,
  waitingForWifi,
  downloading,
  paused,
  extractingAudio,
  completed,
  failed,
  canceled,
}

class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.mediaTitle,
    required this.thumbnailUrl,
    required this.sourceName,
    required this.formatLabel,
    required this.container,
    required this.isAudio,
    required this.requiresAudioExtraction,
    required this.url,
    required this.savePath,
    required this.isPrivate,
    required this.status,
    this.headers = const {},
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.speedBytesPerSec = 0,
    this.errorMessage,
    required this.createdAt,
  });

  final String id;
  final String mediaTitle;
  final String thumbnailUrl;
  final String sourceName;
  final String formatLabel;
  final String container;
  final bool isAudio;
  final bool requiresAudioExtraction;
  final String url;
  final String savePath;
  final bool isPrivate;
  final DownloadStatus status;
  /// Extra request headers the site needs (Referer, User-Agent).
  final Map<String, String> headers;
  final int downloadedBytes;
  final int totalBytes;
  final int speedBytesPerSec;
  final String? errorMessage;
  final DateTime createdAt;

  double get progress {
    if (status == DownloadStatus.completed) return 1.0;
    if (totalBytes <= 0) return 0.0;
    final ratio = downloadedBytes / totalBytes;
    if (ratio < 0) return 0.0;
    if (ratio > 1) return 1.0;
    return ratio;
  }

  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.waitingForWifi ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.paused ||
      status == DownloadStatus.extractingAudio ||
      status == DownloadStatus.failed;

  DownloadTask copyWith({
    String? id,
    String? mediaTitle,
    String? thumbnailUrl,
    String? sourceName,
    String? formatLabel,
    String? container,
    bool? isAudio,
    bool? requiresAudioExtraction,
    String? url,
    String? savePath,
    bool? isPrivate,
    DownloadStatus? status,
    int? downloadedBytes,
    int? totalBytes,
    int? speedBytesPerSec,
    String? errorMessage,
    bool clearErrorMessage = false,
    DateTime? createdAt,
    Map<String, String>? headers,
  }) {
    return DownloadTask(
      id: id ?? this.id,
      mediaTitle: mediaTitle ?? this.mediaTitle,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      sourceName: sourceName ?? this.sourceName,
      formatLabel: formatLabel ?? this.formatLabel,
      container: container ?? this.container,
      isAudio: isAudio ?? this.isAudio,
      requiresAudioExtraction:
          requiresAudioExtraction ?? this.requiresAudioExtraction,
      url: url ?? this.url,
      savePath: savePath ?? this.savePath,
      isPrivate: isPrivate ?? this.isPrivate,
      status: status ?? this.status,
      headers: headers ?? this.headers,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'mediaTitle': mediaTitle,
      'thumbnailUrl': thumbnailUrl,
      'sourceName': sourceName,
      'formatLabel': formatLabel,
      'container': container,
      'isAudio': isAudio,
      'requiresAudioExtraction': requiresAudioExtraction,
      'url': url,
      'savePath': savePath,
      'isPrivate': isPrivate,
      'status': status.name,
      'headers': headers,
      'downloadedBytes': downloadedBytes,
      'totalBytes': totalBytes,
      'speedBytesPerSec': speedBytesPerSec,
      'errorMessage': errorMessage,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    final statusName = json['status']?.toString() ?? DownloadStatus.paused.name;
    final parsedStatus = DownloadStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => DownloadStatus.paused,
    );
    return DownloadTask(
      id: json['id']?.toString() ?? '',
      mediaTitle: json['mediaTitle']?.toString() ?? 'Untitled',
      thumbnailUrl: json['thumbnailUrl']?.toString() ?? '',
      sourceName: json['sourceName']?.toString() ?? 'Open Media',
      formatLabel: json['formatLabel']?.toString() ?? 'MP4',
      container: json['container']?.toString() ?? 'mp4',
      isAudio: json['isAudio'] == true,
      requiresAudioExtraction: json['requiresAudioExtraction'] == true,
      url: json['url']?.toString() ?? '',
      savePath: json['savePath']?.toString() ?? '',
      isPrivate: json['isPrivate'] == true,
      status: parsedStatus,
      headers: (json['headers'] as Map?)?.map(
            (key, value) => MapEntry('$key', '$value'),
          ) ??
          const {},
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      speedBytesPerSec: (json['speedBytesPerSec'] as num?)?.toInt() ?? 0,
      errorMessage: json['errorMessage']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
