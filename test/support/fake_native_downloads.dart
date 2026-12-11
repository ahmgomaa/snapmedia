import 'dart:async';

import 'package:snapmedia/services/native_downloads.dart';

/// One task in the shape the engine reports, with everything a test does not
/// care about defaulted.
NativeTask nativeTask({
  String id = 'dl_1',
  String url = 'https://example.invalid/clip.mp4',
  String pageUrl = 'https://example.invalid/page',
  String title = 'A clip',
  String mime = 'video/mp4',
  String extension = 'mp4',
  String fileName = 'A clip.mp4',
  int state = 1,
  int totalBytes = 100,
  int doneBytes = 50,
  String savedPath = '',
  String savedUri = '',
  String errorCode = '',
  String errorMessage = '',
  int bytesPerSecond = 0,
  int updatedAt = 1700000000000,
}) {
  return NativeTask(
    id: id,
    url: url,
    pageUrl: pageUrl,
    title: title,
    mime: mime,
    extension: extension,
    fileName: fileName,
    state: state,
    totalBytes: totalBytes,
    doneBytes: doneBytes,
    savedPath: savedPath,
    savedUri: savedUri,
    errorCode: errorCode,
    errorMessage: errorMessage,
    bytesPerSecond: bytesPerSecond,
    updatedAt: updatedAt,
  );
}

/// A download engine that lives in memory.
///
/// The manager is a view of the engine, so the tests hand it this instead of
/// the real channel: nothing here touches a platform channel, and every
/// command the manager sends is recorded for the test to read.
class FakeNativeDownloads implements NativeDownloadsClient {
  FakeNativeDownloads({List<NativeTask> tasks = const []})
      : _tasks = List<NativeTask>.of(tasks);

  final List<NativeTask> _tasks;
  final StreamController<List<NativeTask>> _controller =
      StreamController<List<NativeTask>>.broadcast();

  /// Everything the manager asked the engine to do, in order.
  final List<String> calls = <String>[];

  /// The requests that reached the engine, one map per enqueue.
  final List<Map<String, dynamic>> enqueued = <Map<String, dynamic>>[];

  /// The id the next enqueue is accepted as, or empty to refuse it.
  String nextId = 'dl_new';

  /// The message the engine gives when it refuses an enqueue.
  String enqueueError = '';

  List<NativeTask> get queue => List<NativeTask>.unmodifiable(_tasks);

  @override
  Stream<List<NativeTask>> get progress => _controller.stream;

  /// Pushes the current queue to the manager, the way the engine's poll does.
  void emit() => _controller.add(List<NativeTask>.of(_tasks));

  /// Replaces a task and pushes the new queue.
  void push(NativeTask task) {
    final index = _tasks.indexWhere((t) => t.id == task.id);
    if (index == -1) {
      _tasks.add(task);
    } else {
      _tasks[index] = task;
    }
    emit();
  }

  @override
  Future<NativeEnqueueResult> enqueue(Map<String, dynamic> item) async {
    calls.add('enqueue');
    enqueued.add(Map<String, dynamic>.of(item));
    if (nextId.isEmpty) {
      return NativeEnqueueResult(id: '', error: enqueueError);
    }
    // The engine puts the task in its queue straight away, which is what makes
    // the manager's first refresh show a real row rather than a placeholder.
    _tasks.removeWhere((t) => t.id == nextId);
    _tasks.add(
      nativeTask(
        id: nextId,
        url: '${item['url'] ?? ''}',
        pageUrl: '${item['pageUrl'] ?? ''}',
        title: '${item['title'] ?? ''}',
        mime: '${item['mime'] ?? ''}',
        extension: '${item['extension'] ?? ''}',
        fileName: '${item['fileName'] ?? ''}',
        state: 0,
        totalBytes: (item['sizeHint'] as int?) ?? 0,
        doneBytes: 0,
      ),
    );
    return NativeEnqueueResult(id: nextId, error: '');
  }

  @override
  Future<void> pause(String id) async {
    calls.add('pause:$id');
    _setState(id, 2);
  }

  @override
  Future<void> resume(String id) async {
    calls.add('resume:$id');
    // Resuming clears the network park the engine was holding it for.
    _setState(id, 1, errorCode: '');
  }

  @override
  Future<void> cancel(String id) async {
    calls.add('cancel:$id');
    _setState(id, 6);
  }

  @override
  Future<void> retry(String id) async {
    calls.add('retry:$id');
    _setState(id, 0);
  }

  @override
  Future<void> remove(String id) async {
    calls.add('remove:$id');
    _tasks.removeWhere((t) => t.id == id);
    emit();
  }

  @override
  Future<void> resumeAll() async {
    calls.add('resumeAll');
    for (var i = 0; i < _tasks.length; i++) {
      final task = _tasks[i];
      if (task.state == 2 || task.state == 0) {
        _tasks[i] = _copy(task, state: 1, errorCode: '');
      }
    }
    emit();
  }

  @override
  Future<List<NativeTask>> tasks() async => List<NativeTask>.of(_tasks);

  @override
  Future<NativeTask?> task(String id) async {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  void _setState(String id, int state, {String? errorCode}) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    _tasks[index] = _copy(_tasks[index], state: state, errorCode: errorCode);
    emit();
  }

  static NativeTask _copy(
    NativeTask task, {
    required int state,
    String? errorCode,
  }) {
    return NativeTask(
      id: task.id,
      url: task.url,
      pageUrl: task.pageUrl,
      title: task.title,
      mime: task.mime,
      extension: task.extension,
      fileName: task.fileName,
      state: state,
      totalBytes: task.totalBytes,
      doneBytes: task.doneBytes,
      savedPath: task.savedPath,
      savedUri: task.savedUri,
      errorCode: errorCode ?? task.errorCode,
      errorMessage: task.errorMessage,
      bytesPerSecond: task.bytesPerSecond,
      updatedAt: task.updatedAt,
    );
  }
}

/// A task seeded the way the app used to store it, turned into the two things
/// it now takes to show that row: the engine's report of it, and the sidecar
/// entry the manager decorates it with.
({NativeTask task, Map<String, Object> meta}) fromStoredTask(
  Map<String, Object?> stored,
) {
  final status = '${stored['status'] ?? 'completed'}';
  final state = switch (status) {
    'queued' => 0,
    'downloading' => 1,
    'paused' => 2,
    'extractingAudio' => 3,
    'failed' => 5,
    'waitingForWifi' => 2,
    _ => 4,
  };
  final isAudio = stored['isAudio'] == true;
  final isImage = stored['isImage'] == true;
  final createdAt = DateTime.tryParse('${stored['createdAt'] ?? ''}') ??
      DateTime.fromMillisecondsSinceEpoch(0);
  return (
    task: nativeTask(
      id: '${stored['id']}',
      url: '${stored['url'] ?? ''}',
      title: '${stored['mediaTitle'] ?? ''}',
      mime: isImage ? 'image/jpeg' : (isAudio ? 'audio/mp4' : 'video/mp4'),
      extension: '${stored['container'] ?? ''}',
      state: state,
      totalBytes: (stored['totalBytes'] as int?) ?? 0,
      doneBytes: (stored['downloadedBytes'] as int?) ?? 0,
      savedPath: '${stored['savePath'] ?? ''}',
      errorCode: status == 'waitingForWifi' ? 'waiting_wifi' : '',
      errorMessage: '${stored['errorMessage'] ?? ''}',
      bytesPerSecond: (stored['speedBytesPerSec'] as int?) ?? 0,
      updatedAt: createdAt.millisecondsSinceEpoch,
    ),
    meta: <String, Object>{
      'thumbnailUrl': '${stored['thumbnailUrl'] ?? ''}',
      'sourceName': '${stored['sourceName'] ?? ''}',
      'formatLabel': '${stored['formatLabel'] ?? ''}',
      'isAudio': isAudio,
      'isImage': isImage,
    },
  );
}
