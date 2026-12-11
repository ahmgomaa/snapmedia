import 'failure_cause.dart';

enum DownloadStatus {
  queued,
  waitingForWifi,
  downloading,
  paused,
  extractingAudio,
  completed,
  failed,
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
    this.isImage = false,
    required this.requiresAudioExtraction,
    required this.url,
    required this.savePath,
    required this.status,
    this.headers = const {},
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.speedBytesPerSec = 0,
    this.errorMessage,
    this.failureCause,
    required this.createdAt,
  });

  final String id;
  final String mediaTitle;
  final String thumbnailUrl;
  final String sourceName;
  final String formatLabel;
  final String container;
  final bool isAudio;

  /// A downloaded photo: play means preview, and the file is an image.
  final bool isImage;
  final bool requiresAudioExtraction;
  final String url;
  final String savePath;
  final DownloadStatus status;
  /// Extra request headers the site needs (Referer, User-Agent).
  final Map<String, String> headers;
  final int downloadedBytes;
  final int totalBytes;
  final int speedBytesPerSec;
  final String? errorMessage;

  /// Why the download failed, when the app could tell. [errorMessage] keeps the
  /// raw text for diagnostics; the UI shows the cause.
  final FailureCause? failureCause;
  final DateTime createdAt;

  double get progress {
    if (status == DownloadStatus.completed) return 1.0;
    if (totalBytes <= 0) return 0.0;
    final ratio = downloadedBytes / totalBytes;
    if (ratio < 0) return 0.0;
    if (ratio > 1) return 1.0;
    return ratio;
  }

  DownloadTask copyWith({
    String? id,
    String? mediaTitle,
    String? thumbnailUrl,
    String? sourceName,
    String? formatLabel,
    String? container,
    bool? isAudio,
    bool? isImage,
    bool? requiresAudioExtraction,
    String? url,
    String? savePath,
    DownloadStatus? status,
    int? downloadedBytes,
    int? totalBytes,
    int? speedBytesPerSec,
    String? errorMessage,
    FailureCause? failureCause,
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
      isImage: isImage ?? this.isImage,
      requiresAudioExtraction:
          requiresAudioExtraction ?? this.requiresAudioExtraction,
      url: url ?? this.url,
      savePath: savePath ?? this.savePath,
      status: status ?? this.status,
      headers: headers ?? this.headers,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      failureCause:
          clearErrorMessage ? null : (failureCause ?? this.failureCause),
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
      'isImage': isImage,
      'requiresAudioExtraction': requiresAudioExtraction,
      'url': url,
      'savePath': savePath,
      'status': status.name,
      'headers': headers,
      'downloadedBytes': downloadedBytes,
      'totalBytes': totalBytes,
      'speedBytesPerSec': speedBytesPerSec,
      'errorMessage': errorMessage,
      'failureCause': failureCause?.name,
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
      isImage: json['isImage'] == true,
      requiresAudioExtraction: json['requiresAudioExtraction'] == true,
      url: json['url']?.toString() ?? '',
      savePath: json['savePath']?.toString() ?? '',
      status: parsedStatus,
      headers: (json['headers'] as Map?)?.map(
            (key, value) => MapEntry('$key', '$value'),
          ) ??
          const {},
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      speedBytesPerSec: (json['speedBytesPerSec'] as num?)?.toInt() ?? 0,
      errorMessage: json['errorMessage']?.toString(),
      failureCause: json['failureCause'] == null
          ? null
          : FailureCause.values.firstWhere(
              (c) => c.name == json['failureCause'].toString(),
              orElse: () => FailureCause.unknown,
            ),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
