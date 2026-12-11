import 'dart:async';

import 'package:flutter/services.dart';

/// One task as the download engine reports it.
class NativeTask {
  const NativeTask({
    required this.id,
    required this.url,
    required this.title,
    required this.fileName,
    required this.state,
    required this.totalBytes,
    required this.doneBytes,
    required this.savedPath,
    required this.savedUri,
    required this.errorMessage,
    required this.bytesPerSecond,
    required this.updatedAt,
    this.mime = '',
    this.extension = '',
    this.pageUrl = '',
    this.errorCode = '',
  });

  final String id;
  final String url;
  final String pageUrl;
  final String title;
  final String mime;
  final String extension;
  final String fileName;

  /// 0 queued, 1 running, 2 paused, 3 saving, 4 done, 5 failed, 6 canceled.
  final int state;
  final int totalBytes;
  final int doneBytes;
  final String savedPath;
  final String savedUri;
  final String errorCode;
  final String errorMessage;
  final int bytesPerSecond;
  final int updatedAt;

  bool get isDone => state == 4;
  bool get isFailed => state == 5;
  bool get isCanceled => state == 6;
  bool get isPaused => state == 2;
  bool get isQueued => state == 0;
  bool get isRunning => state == 1 || state == 3;

  double get progress {
    if (totalBytes <= 0) return 0;
    return (doneBytes / totalBytes).clamp(0.0, 1.0);
  }

  static NativeTask fromMap(Map<dynamic, dynamic> map) {
    int intOf(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse('$value') ?? 0;
    }

    String strOf(Object? value) => value == null ? '' : '$value';

    return NativeTask(
      id: strOf(map['id']),
      url: strOf(map['url']),
      pageUrl: strOf(map['pageUrl']),
      title: strOf(map['title']),
      mime: strOf(map['mime']),
      extension: strOf(map['extension']),
      fileName: strOf(map['fileName']),
      state: intOf(map['state']),
      totalBytes: intOf(map['totalBytes']),
      doneBytes: intOf(map['doneBytes']),
      savedPath: strOf(map['savedPath']),
      savedUri: strOf(map['savedUri']),
      errorCode: strOf(map['errorCode']),
      errorMessage: strOf(map['errorMessage']),
      bytesPerSecond: intOf(map['bytesPerSecond']),
      updatedAt: intOf(map['updatedAt']),
    );
  }
}

/// What the engine said when asked to enqueue something.
class NativeEnqueueResult {
  const NativeEnqueueResult({required this.id, required this.error, this.task});

  final String id;
  final String error;
  final NativeTask? task;

  bool get accepted => id.isNotEmpty;
}

/// What the manager needs from the download engine.
///
/// A small interface so the manager can be handed a fake in tests and never
/// touch a platform channel there: an EventChannel with no platform side keeps
/// a test binding open, and the golden suite hung on exactly that.
abstract class NativeDownloadsClient {
  /// The queue whenever it changed.
  Stream<List<NativeTask>> get progress;

  Future<NativeEnqueueResult> enqueue(Map<String, dynamic> item);
  Future<void> pause(String id);
  Future<void> resume(String id);
  Future<void> cancel(String id);
  Future<void> retry(String id);
  Future<void> remove(String id);

  /// Unparks everything the engine is holding for Wi-Fi.
  Future<void> resumeAll();

  Future<List<NativeTask>> tasks();
  Future<NativeTask?> task(String id);
}

/// The Flutter side of the download engine.
///
/// Nothing here transfers a byte: it asks the native queue to do the work and
/// reads the queue back. The engine owns the transfer, the part files and the
/// persistence; this is a view of it.
class NativeDownloads implements NativeDownloadsClient {
  NativeDownloads({
    MethodChannel? channel,
    EventChannel? events,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _events = events ?? const EventChannel(eventsName);

  static const String channelName = 'com.snapmedia.app/downloads';
  static const String eventsName = 'com.snapmedia.app/downloads/progress';

  final MethodChannel _channel;
  final EventChannel _events;

  Stream<List<NativeTask>>? _progress;

  /// The queue whenever it changed. One shared subscription, so several
  /// listeners cost one native poll.
  @override
  Stream<List<NativeTask>> get progress {
    return _progress ??= _events
        .receiveBroadcastStream()
        .map((event) {
          if (event is! List) return const <NativeTask>[];
          return event
              .whereType<Map<dynamic, dynamic>>()
              .map(NativeTask.fromMap)
              .toList(growable: false);
        })
        .asBroadcastStream();
  }

  @override
  Future<NativeEnqueueResult> enqueue(Map<String, dynamic> item) async {
    final reply = await _channel.invokeMapMethod<String, dynamic>(
      'enqueue',
      item,
    );
    if (reply == null) {
      return const NativeEnqueueResult(id: '', error: 'The download engine did not answer.');
    }
    final rawTask = reply['task'];
    return NativeEnqueueResult(
      id: '${reply['id'] ?? ''}',
      error: '${reply['error'] ?? ''}',
      task: rawTask is Map ? NativeTask.fromMap(rawTask) : null,
    );
  }

  @override
  Future<void> pause(String id) => _channel.invokeMethod<void>('pause', {'id': id});
  @override
  Future<void> resume(String id) => _channel.invokeMethod<void>('resume', {'id': id});
  @override
  Future<void> cancel(String id) => _channel.invokeMethod<void>('cancel', {'id': id});
  @override
  Future<void> retry(String id) => _channel.invokeMethod<void>('retry', {'id': id});
  @override
  Future<void> remove(String id) => _channel.invokeMethod<void>('remove', {'id': id});

  /// Unparks everything the engine is holding for Wi-Fi, which is what turning
  /// the restriction off has to do: no network change fires for a setting.
  @override
  Future<void> resumeAll() => _channel.invokeMethod<void>('resumeAll');

  @override
  Future<List<NativeTask>> tasks() async {
    final list = await _channel.invokeListMethod<dynamic>('tasks');
    if (list == null) return const [];
    return list
        .whereType<Map<dynamic, dynamic>>()
        .map(NativeTask.fromMap)
        .toList(growable: false);
  }

  @override
  Future<NativeTask?> task(String id) async {
    final map = await _channel.invokeMapMethod<String, dynamic>('task', {'id': id});
    return map == null ? null : NativeTask.fromMap(map);
  }
}
