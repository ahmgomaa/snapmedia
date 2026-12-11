import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_task.dart';
import '../models/failure_cause.dart';
import '../models/media_item.dart';
import 'native_downloads.dart';
import 'settings_service.dart';

/// Display-only data the engine does not carry, kept by task id.
///
/// The native task has everything a row needs except the thumbnail, the site
/// name, the format label and whether the file is audio or a photo. Those come
/// from the picker, so they are remembered here. A task the engine no longer
/// reports is dropped from this map, so it can never resurrect a removed task.
class _TaskMeta {
  const _TaskMeta({
    this.thumbnailUrl = '',
    this.sourceName = '',
    this.formatLabel = '',
    this.isAudio = false,
    this.isImage = false,
  });

  final String thumbnailUrl;
  final String sourceName;
  final String formatLabel;
  final bool isAudio;
  final bool isImage;

  Map<String, dynamic> toJson() => {
        'thumbnailUrl': thumbnailUrl,
        'sourceName': sourceName,
        'formatLabel': formatLabel,
        'isAudio': isAudio,
        'isImage': isImage,
      };

  static _TaskMeta fromJson(Map<String, dynamic> json) => _TaskMeta(
        thumbnailUrl: '${json['thumbnailUrl'] ?? ''}',
        sourceName: '${json['sourceName'] ?? ''}',
        formatLabel: '${json['formatLabel'] ?? ''}',
        isAudio: json['isAudio'] == true,
        isImage: json['isImage'] == true,
      );
}

/// A view of the download engine's queue.
///
/// The engine owns the transfer: part files, ranges, retries, the foreground
/// service and the persisted queue. This class asks it to enqueue and to
/// pause, resume, cancel or retry, and renders what it reports. It does not
/// download anything itself.
class DownloadManagerService extends ChangeNotifier {
  DownloadManagerService({
    // Kept in the signature so callers do not change: the engine reads the
    // three download settings straight from shared_preferences itself.
    required SettingsService settingsService,
    NativeDownloadsClient? native,
  }) : _native = native ?? NativeDownloads();

  static const String _keyMeta = 'snapmedia_task_meta';

  /// Bounded: the sidecar only decorates rows the engine still reports, and it
  /// is trimmed to this many entries whenever it is loaded or written.
  static const int _maxMeta = 200;

  final NativeDownloadsClient _native;

  SharedPreferences? _prefs;
  StreamSubscription<List<NativeTask>>? _progressSub;
  final List<DownloadTask> _tasks = [];
  final Map<String, _TaskMeta> _meta = {};
  bool _disposed = false;

  List<DownloadTask> get allTasks => List.unmodifiable(_tasks);

  List<DownloadTask> get activeQueueTasks => _tasks
      .where((t) => t.status != DownloadStatus.completed)
      .toList();

  List<DownloadTask> get completedTasks => _tasks
      .where((t) => t.status == DownloadStatus.completed)
      .toList();

  int get activeBadgeCount => _tasks
      .where((t) =>
          t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.queued ||
          t.status == DownloadStatus.extractingAudio)
      .length;

  DownloadTask? taskById(String id) {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  Future<void> init([SharedPreferences? prefs]) async {
    _prefs = prefs ?? await SharedPreferences.getInstance();
    _loadMeta();
    await _refresh();
    _progressSub ??= _native.progress.listen(
      _apply,
      onError: (Object error) {
        // A dropped stream is not a reason to show an empty queue; the next
        // refresh puts the real state back.
        unawaited(_refresh());
      },
    );
  }

  Future<void> _refresh() async {
    try {
      _apply(await _native.tasks());
    } catch (_) {
      // Keep whatever is on screen; the stream will correct it.
    }
  }

  void _apply(List<NativeTask> tasks) {
    if (_disposed) return;
    // A canceled task is on its way out; the UI has no row for it.
    final visible = tasks.where((t) => !t.isCanceled).toList();
    final live = <String>{for (final task in visible) task.id};
    // Pruning here is what keeps the sidecar bounded and stops it from ever
    // decorating, or inventing, a task the engine has dropped.
    _meta.removeWhere((id, _) => !live.contains(id));
    _tasks
      ..clear()
      ..addAll(visible.map(_viewOf));
    notifyListeners();
  }

  DownloadTask _viewOf(NativeTask task) {
    final meta = _meta[task.id];
    final isAudio = meta?.isAudio ?? task.mime.startsWith('audio/');
    final isImage = meta?.isImage ?? task.mime.startsWith('image/');
    return DownloadTask(
      id: task.id,
      mediaTitle: task.title,
      thumbnailUrl: meta?.thumbnailUrl ?? '',
      sourceName: meta?.sourceName ?? '',
      formatLabel: meta?.formatLabel ??
          (task.extension.isEmpty ? '' : task.extension.toUpperCase()),
      container: task.extension,
      isAudio: isAudio,
      isImage: isImage,
      requiresAudioExtraction: false,
      url: task.url,
      savePath: task.savedPath,
      savedUri: task.savedUri,
      status: _statusOf(task),
      totalBytes: task.totalBytes > 0 ? task.totalBytes : 0,
      downloadedBytes: task.doneBytes,
      speedBytesPerSec: task.bytesPerSecond,
      errorMessage: task.errorMessage.isEmpty ? null : task.errorMessage,
      failureCause: _causeOf(task.errorCode),
      createdAt: DateTime.fromMillisecondsSinceEpoch(task.updatedAt),
    );
  }

  /// The engine's error code as the cause the UI knows. The engine's own
  /// sentence is what the card shows; this is the fallback for a failure it
  /// could not name. A refusal is not mapped to a dead link: 403 is the site
  /// saying no, which is a different fact from 404.
  static FailureCause? _causeOf(String code) {
    switch (code) {
      case 'network':
      case 'http':
      case 'stalled':
        return FailureCause.network;
      case 'no_space':
        return FailureCause.noSpace;
      case 'permission':
      case 'disk':
        return FailureCause.permission;
      case '':
        return null;
      default:
        return FailureCause.unknown;
    }
  }

  static DownloadStatus _statusOf(NativeTask task) {
    // The engine parks a task it may not start on the current network; it is
    // waiting, not paused by the user.
    if (task.errorCode == 'waiting_wifi') return DownloadStatus.waitingForWifi;
    switch (task.state) {
      case 0:
        return DownloadStatus.queued;
      case 1:
        return DownloadStatus.downloading;
      case 2:
        return DownloadStatus.paused;
      case 3:
        return DownloadStatus.extractingAudio;
      case 4:
        return DownloadStatus.completed;
      case 5:
        return DownloadStatus.failed;
      case 6:
        // Canceled tasks are filtered out before they reach here.
        return DownloadStatus.failed;
      default:
        return DownloadStatus.queued;
    }
  }

  // ------------------------------------------------------------- enqueueing

  /// Queues one format of [item]. When [audio] is given the engine downloads
  /// that stream too and joins the two into one file with sound.
  Future<DownloadTask> enqueueDownload({
    required MediaItem item,
    required MediaFormatOption format,
    MediaFormatOption? audio,
  }) async {
    final request = <String, dynamic>{
      'url': format.url,
      'pageUrl': item.pageUrl ?? '',
      'title': item.title,
      'mime': _mimeFor(format),
      'extension': format.isImage
          ? _imageExtension(format.container)
          : format.container.toLowerCase(),
      'kind': format.isImage ? 2 : (format.isAudio ? 1 : 0),
      'width': 0,
      'height': format.height,
      'sizeHint': format.sizeBytes ?? 0,
      'origin': item.sourceName,
      'headers': format.headers,
      'extractor': false,
    };
    if (audio != null) {
      request['audioUrl'] = audio.url;
      request['audioMime'] = _mimeFor(audio);
      request['audioExtension'] = audio.container.toLowerCase();
      request['audioHeaders'] = audio.headers;
    }
    return _enqueue(
      request,
      meta: _TaskMeta(
        thumbnailUrl: item.thumbnailUrl,
        sourceName: item.sourceName,
        formatLabel: format.label,
        isAudio: format.isAudio,
        isImage: format.isImage,
      ),
    );
  }

  /// Queues a direct media URL, which is what a site extractor hands back.
  Future<DownloadTask> enqueueDirect({
    required String title,
    required String url,
    required String container,
    required bool isAudio,
    bool isImage = false,
    required int sizeBytes,
    required String sourceName,
    required Map<String, String> headers,
    String thumbnailUrl = '',
    int height = 0,
    Map<String, String> audioHeaders = const {},
    String? audioUrl,
    String audioExtension = '',
  }) async {
    final ext = isImage
        ? _imageExtension(container)
        : (container.isEmpty ? 'mp4' : container.toLowerCase());
    final request = <String, dynamic>{
      'url': url,
      'title': title,
      'mime': isImage
          ? 'image/jpeg'
          : (isAudio ? 'audio/mp4' : 'video/mp4'),
      'extension': ext,
      'kind': isImage ? 2 : (isAudio ? 1 : 0),
      'height': height,
      'sizeHint': sizeBytes,
      'origin': sourceName,
      'headers': headers,
      'extractor': false,
    };
    if (audioUrl != null && audioUrl.isNotEmpty) {
      request['audioUrl'] = audioUrl;
      request['audioMime'] = 'audio/mp4';
      request['audioExtension'] =
          audioExtension.isEmpty ? 'm4a' : audioExtension;
      request['audioHeaders'] = audioHeaders;
    }
    return _enqueue(
      request,
      meta: _TaskMeta(
        thumbnailUrl: thumbnailUrl,
        sourceName: sourceName,
        formatLabel: isImage ? 'photo' : (isAudio ? 'audio' : 'video'),
        isAudio: isAudio,
        isImage: isImage,
      ),
    );
  }

  Future<DownloadTask> _enqueue(
    Map<String, dynamic> request, {
    required _TaskMeta meta,
  }) async {
    final result = await _native.enqueue(request);
    if (!result.accepted) {
      throw DownloadRejected(
        result.error.isEmpty ? 'The download engine refused that link.' : result.error,
      );
    }
    _meta[result.id] = meta;
    _trimMeta();
    await _saveMeta();
    await _refresh();
    return taskById(result.id) ??
        (result.task != null
            ? _viewOf(result.task!)
            : _placeholder(result.id, request, meta));
  }

  /// Shown for the moment between the engine accepting a task and its first
  /// queue snapshot arriving.
  DownloadTask _placeholder(
    String id,
    Map<String, dynamic> request,
    _TaskMeta meta,
  ) {
    return DownloadTask(
      id: id,
      mediaTitle: '${request['title'] ?? ''}',
      thumbnailUrl: meta.thumbnailUrl,
      sourceName: meta.sourceName,
      formatLabel: meta.formatLabel,
      container: '${request['extension'] ?? ''}',
      isAudio: meta.isAudio,
      isImage: meta.isImage,
      requiresAudioExtraction: false,
      url: '${request['url'] ?? ''}',
      savePath: '',
      status: DownloadStatus.queued,
      totalBytes: (request['sizeHint'] as int?) ?? 0,
      createdAt: DateTime.now(),
    );
  }

  static String _mimeFor(MediaFormatOption option) {
    if (option.isImage) return 'image/jpeg';
    if (option.isAudio) return 'audio/mp4';
    return 'video/mp4';
  }

  /// An image post has to land as an image file whatever the site called it.
  static String _imageExtension(String container) {
    final ext = container.trim().toLowerCase();
    if (const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'}.contains(ext)) {
      return ext;
    }
    return 'jpg';
  }

  // --------------------------------------------------------------- commands

  Future<void> pauseTask(String taskId) async {
    await _native.pause(taskId);
    await _refresh();
  }

  Future<void> resumeTask(String taskId) async {
    await _native.resume(taskId);
    await _refresh();
  }

  Future<void> cancelAndDeleteTask(String taskId) async {
    await _native.cancel(taskId);
    await _native.remove(taskId);
    _meta.remove(taskId);
    await _saveMeta();
    await _refresh();
  }

  Future<void> pauseAll() async {
    // Queued tasks are paused too: the engine fills a freed slot from the
    // queue, so pausing only what is running lets a queued task start.
    for (final task in activeQueueTasks) {
      if (task.status == DownloadStatus.downloading ||
          task.status == DownloadStatus.queued) {
        await _native.pause(task.id);
      }
    }
    await _refresh();
  }

  /// Resumes everything the engine paused or parked, including after the
  /// user turns Wi-Fi-only off.
  Future<void> resumeAll() async {
    await _native.resumeAll();
    await _refresh();
  }

  /// Kept for the settings screen, which turns the restriction off and has to
  /// unpark what it parked: no network change fires for a setting.
  ///
  /// Only the tasks the engine parked for the network are resumed. Asking the
  /// engine to resume everything would also restart the transfers the user
  /// paused by hand, and the ones that failed.
  Future<void> resumeWaitingForWifiTasks() async {
    final parked = allTasks
        .where((task) => task.status == DownloadStatus.waitingForWifi)
        .map((task) => task.id)
        .toList();
    if (parked.isEmpty) return;
    for (final id in parked) {
      await _native.resume(id);
    }
    await _refresh();
  }

  /// Walks the finished downloads to total what they weigh on disk.
  Future<({int totalBytes, int totalCount})> computeStorageStats() async {
    var totalBytes = 0;
    var totalCount = 0;
    for (final task in completedTasks) {
      var size = task.totalBytes;
      if (task.savePath.isNotEmpty) {
        try {
          final file = File(task.savePath);
          if (await file.exists()) size = await file.length();
        } catch (_) {}
      }
      totalBytes += size;
      totalCount++;
    }
    return (totalBytes: totalBytes, totalCount: totalCount);
  }

  // ------------------------------------------------------------------ meta

  void _loadMeta() {
    final raw = _prefs?.getString(_keyMeta);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map) {
          _meta['${entry.key}'] =
              _TaskMeta.fromJson(Map<String, dynamic>.from(value));
        }
      }
    } catch (_) {
      _meta.clear();
    }
    _trimMeta();
  }

  void _trimMeta() {
    if (_meta.length <= _maxMeta) return;
    // Oldest first: the map is written in queue order, so the front is stale.
    final excess = _meta.length - _maxMeta;
    for (final key in _meta.keys.take(excess).toList()) {
      _meta.remove(key);
    }
  }

  Future<void> _saveMeta() async {
    _trimMeta();
    final payload = <String, dynamic>{
      for (final entry in _meta.entries) entry.key: entry.value.toJson(),
    };
    try {
      await _prefs?.setString(_keyMeta, jsonEncode(payload));
    } catch (_) {
      // The sidecar is decoration; losing it costs a thumbnail, not a file.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _progressSub?.cancel();
    super.dispose();
  }
}

/// The engine refused the request, usually because the link or the pair of
/// codecs cannot be downloaded.
class DownloadRejected implements Exception {
  const DownloadRejected(this.message);

  final String message;

  @override
  String toString() => message;
}
