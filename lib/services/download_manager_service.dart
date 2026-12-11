import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/download_task.dart';
import '../models/failure_cause.dart';
import '../models/media_item.dart';
import '../utils/format_utils.dart';
import 'audio_extractor_service.dart';
import 'settings_service.dart';

class DownloadManagerService extends ChangeNotifier {
  DownloadManagerService({
    required SettingsService settingsService,
    AudioExtractorService? audioExtractor,
    Dio? dio,
  })  : _settings = settingsService,
        _audioExtractor = audioExtractor ?? AudioExtractorService(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(minutes: 10),
                followRedirects: true,
              ),
            );

  static const String _keyTasks = 'snapmedia_download_tasks';

  /// How many finished downloads stay in the saved list. Everything older is
  /// dropped from the list (the files stay on disk), so the startup decode and
  /// every save stay proportional to recent work, not to all-time history.
  static const int _maxPersistedCompleted = 50;

  /// Progress ticks land far more often than a frame needs to change; one
  /// notification per window keeps listeners off the transfer's back.
  static const Duration _notifyWindow = Duration(milliseconds: 400);
  static const Duration _saveDebounce = Duration(milliseconds: 400);

  final SettingsService _settings;
  final AudioExtractorService _audioExtractor;
  final Dio _dio;

  SharedPreferences? _prefs;
  Timer? _notifyTimer;
  Timer? _saveTimer;
  bool _saveQueued = false;
  final List<DownloadTask> _tasks = [];
  final Map<String, CancelToken> _activeCancelTokens = {};
  /// Task id -> the claim token of the attempt that holds it. Registered
  /// synchronously at the top of [_executeDownload], so a pause-then-resume
  /// cannot start a second writer on the same .part file and a second pump
  /// cannot double-count a slot. The token is what lets a 416 retry hand its
  /// own claim to the retried attempt: the claim survives, and only the frame
  /// that still owns it releases it.
  final Map<String, Object> _runningClaims = {};
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  List<DownloadTask> get allTasks => List.unmodifiable(_tasks);

  DownloadTask? taskById(String id) {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  List<DownloadTask> get activeQueueTasks =>
      _tasks.where((t) => t.status != DownloadStatus.completed).toList();

  List<DownloadTask> get completedTasks => _tasks
      .where((t) => t.status == DownloadStatus.completed)
      .toList();

  int get activeBadgeCount => _tasks
      .where((t) =>
          t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.queued ||
          t.status == DownloadStatus.waitingForWifi ||
          t.status == DownloadStatus.extractingAudio)
      .length;

  Future<void> init([SharedPreferences? prefs]) async {
    _prefs = prefs ?? await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_keyTasks);
    _tasks.clear();
    if (raw != null && raw.isNotEmpty) {
      List<dynamic> decoded = const [];
      try {
        decoded = raw.length > 2048
            ? await Isolate.run(() => jsonDecode(raw) as List<dynamic>)
            : jsonDecode(raw) as List<dynamic>;
      } catch (_) {
        // The stored list is unreadable as a whole. Start from nothing here
        // rather than throwing the user's files away: the files stay on disk
        // and the next save rewrites the list.
        decoded = const [];
      }
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) continue;
        try {
          var task = DownloadTask.fromJson(entry);
          if (task.status == DownloadStatus.downloading ||
              task.status == DownloadStatus.extractingAudio ||
              task.status == DownloadStatus.queued) {
            task = task.copyWith(
              status: DownloadStatus.paused,
              speedBytesPerSec: 0,
            );
          } else if (task.status == DownloadStatus.waitingForWifi) {
            // The restriction may be off now; let the pump decide again
            // instead of leaving it parked for a Wi-Fi check nobody repeats.
            task = task.copyWith(status: DownloadStatus.queued);
          }
          _tasks.add(task);
        } catch (_) {
          // One unparseable entry must not cost the others.
        }
      }
    }
    _pruneCompleted();

    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
          if (!_settings.wifiOnly || _hasWifiOrEthernet(results)) {
            resumeWaitingForWifiTasks();
          }
        });
      } catch (_) {
        // Ignore connectivity listener errors in unsupported test runners.
      }
    }
    notifyListeners();
    unawaited(_pumpQueue());
  }

  bool _hasWifiOrEthernet(List<ConnectivityResult> results) {
    return results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet);
  }

  Future<bool> _isWifiAvailable() async {
    if (!_settings.wifiOnly) return true;
    try {
      final results = await Connectivity().checkConnectivity();
      return _hasWifiOrEthernet(results);
    } catch (_) {
      return true;
    }
  }

  /// Moves tasks parked in [DownloadStatus.waitingForWifi] back into the queue.
  ///
  /// Called when Wi-Fi appears, and by the settings screen when the user turns
  /// Wi-Fi-only off while downloads are parked.
  void resumeWaitingForWifiTasks() {
    var changed = false;
    for (var i = 0; i < _tasks.length; i++) {
      if (_tasks[i].status == DownloadStatus.waitingForWifi) {
        _tasks[i] = _tasks[i].copyWith(status: DownloadStatus.queued);
        changed = true;
      }
    }
    if (changed) {
      _saveTasks();
      notifyListeners();
      _pumpQueue();
    }
  }

  Future<DownloadTask> enqueueDownload({
    required MediaItem item,
    required MediaFormatOption format,
  }) async {
    final targetDir = await _downloadsDirectory();

    final baseName = FormatUtils.sanitizeFileName(item.title);
    final suffix = DateTime.now().millisecondsSinceEpoch % 100000;
    final ext = _extensionFor(format.container, isImage: format.isImage);
    final fileName = '${baseName}_$suffix.$ext';
    final savePath = p.join(targetDir.path, fileName);

    final task = DownloadTask(
      id: 'dl_${DateTime.now().microsecondsSinceEpoch}',
      mediaTitle: item.title,
      thumbnailUrl: item.thumbnailUrl,
      sourceName: item.sourceName,
      formatLabel: format.label,
      container: ext,
      isAudio: format.isAudio,
      isImage: format.isImage,
      requiresAudioExtraction: format.requiresAudioExtraction,
      url: format.url,
      savePath: savePath,
      status: DownloadStatus.queued,
      totalBytes: format.sizeBytes ?? 0,
      createdAt: DateTime.now(),
      headers: format.headers,
    );

    _tasks.insert(0, task);
    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
    return task;
  }

  /// Queues a direct media URL (what a site extractor returns) as a normal task.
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
  }) async {
    final targetDir = await _downloadsDirectory();
    final baseName = FormatUtils.sanitizeFileName(title);
    final suffix = DateTime.now().millisecondsSinceEpoch % 100000;
    final ext = _extensionFor(container, isImage: isImage);
    final savePath = p.join(targetDir.path, '${baseName}_$suffix.$ext');
    final task = DownloadTask(
      id: 'dl_${DateTime.now().microsecondsSinceEpoch}',
      mediaTitle: title,
      thumbnailUrl: thumbnailUrl,
      sourceName: sourceName,
      formatLabel: isImage ? 'photo' : (isAudio ? 'audio' : 'video'),
      container: ext,
      isAudio: isAudio,
      isImage: isImage,
      requiresAudioExtraction: false,
      url: url,
      savePath: savePath,
      status: DownloadStatus.queued,
      totalBytes: sizeBytes,
      createdAt: DateTime.now(),
      headers: headers,
    );
    _tasks.insert(0, task);
    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
    return task;
  }

  /// An image post has to land as an image file whatever the site called its
  /// container, or the download saves a file nothing can open as a photo.
  static String _extensionFor(String container, {required bool isImage}) {
    final ext = container.trim().toLowerCase();
    if (!isImage) return ext.isEmpty ? 'mp4' : ext;
    if (const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'}.contains(ext)) {
      return ext;
    }
    return 'jpg';
  }

  Future<void> pauseTask(String taskId) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;

    _activeCancelTokens[taskId]?.cancel('Paused by user');
    _activeCancelTokens.remove(taskId);

    _tasks[idx] = _tasks[idx].copyWith(
      status: DownloadStatus.paused,
      speedBytesPerSec: 0,
    );
    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
  }

  Future<void> resumeTask(String taskId) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final task = _tasks[idx];
    if (task.status == DownloadStatus.completed ||
        task.status == DownloadStatus.downloading ||
        task.status == DownloadStatus.extractingAudio) {
      return;
    }

    _tasks[idx] = task.copyWith(
      status: DownloadStatus.queued,
      clearErrorMessage: true,
    );
    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
  }

  Future<void> pauseAll() async {
    for (var i = 0; i < _tasks.length; i++) {
      final t = _tasks[i];
      if (t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.queued ||
          t.status == DownloadStatus.waitingForWifi) {
        _activeCancelTokens[t.id]?.cancel('Paused all');
        _activeCancelTokens.remove(t.id);
        _tasks[i] = t.copyWith(
          status: DownloadStatus.paused,
          speedBytesPerSec: 0,
        );
      }
    }
    await _saveTasks();
    notifyListeners();
  }

  Future<void> resumeAll() async {
    for (var i = 0; i < _tasks.length; i++) {
      final t = _tasks[i];
      if (t.status == DownloadStatus.paused ||
          t.status == DownloadStatus.failed ||
          t.status == DownloadStatus.waitingForWifi) {
        _tasks[i] = t.copyWith(
          status: DownloadStatus.queued,
          clearErrorMessage: true,
        );
      }
    }
    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
  }

  Future<void> cancelAndDeleteTask(String taskId) async {
    _activeCancelTokens[taskId]?.cancel('Canceled by user');
    _activeCancelTokens.remove(taskId);

    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final task = _tasks.removeAt(idx);

    for (final path in [
      task.savePath,
      _partFilePath(task),
      _tempVideoFilePath(task),
    ]) {
      try {
        final f = File(path);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }

    await _saveTasks();
    notifyListeners();
    unawaited(_pumpQueue());
  }

  Future<void> _pumpQueue() async {
    final wifiReady = await _isWifiAvailable();

    // Counted after the Wi-Fi check and from the in-flight set, so the slots
    // reflect transfers that are actually running.
    var availableSlots =
        _settings.maxConcurrentDownloads - _runningClaims.length;
    if (availableSlots <= 0) return;

    var parked = false;
    for (var i = 0; i < _tasks.length && availableSlots > 0; i++) {
      final task = _tasks[i];
      if (task.status != DownloadStatus.queued) continue;

      // A transfer still unwinding from a pause holds the claim. Leave the
      // task queued and let the frame that releases the claim pump again: a
      // resume that lands in that window must not be marked downloading and
      // then dropped.
      if (_runningClaims.containsKey(task.id)) continue;

      if (!wifiReady) {
        _tasks[i] = task.copyWith(status: DownloadStatus.waitingForWifi);
        parked = true;
        continue;
      }

      availableSlots--;
      // _executeDownload takes the claim synchronously before its first await,
      // so a concurrent pump sees the slot taken even though the status change
      // lands a moment later.
      unawaited(_executeDownload(task.id));
    }

    if (parked) _scheduleSave();
    await _saveTasks();
    notifyListeners();
  }

  /// Every download lands in one folder inside the app's own storage.
  Future<Directory> _downloadsDirectory() async {
    final docDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docDir.path, 'downloads'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _tempVideoFilePath(DownloadTask task) {
    return task.requiresAudioExtraction
        ? '${task.savePath}.source.mp4'
        : task.savePath;
  }

  /// What the user is told when a download fails.
  ///
  /// Never the exception: a status code or a Dio type is not a sentence a
  /// person can act on. The raw error goes to the log, the card gets this.
  static String _friendlyError(Object error) {
    // A failure the app itself diagnosed (the audio extractor, for instance)
    // already carries a sentence meant for a person.
    if (error is PlatformException) {
      final message = error.message;
      if (message != null && message.trim().isNotEmpty) return message.trim();
      return 'That file could not be converted to audio.';
    }
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (code == 401 || code == 403) {
        return 'The site refused this download. Open the page again and retry.';
      }
      if (code == 404 || code == 410) {
        return 'That file is no longer on the site.';
      }
      if (code == 416) {
        return 'The download could not be resumed, so it was restarted.';
      }
      if (code != null && code >= 500) {
        return 'The site had a problem. Try again in a moment.';
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'The connection timed out. Check your connection and retry.';
        case DioExceptionType.connectionError:
          return 'No connection to the site.';
        case DioExceptionType.badCertificate:
          return 'The site could not be verified.';
        case DioExceptionType.cancel:
          return 'The download was stopped.';
        case DioExceptionType.badResponse:
        case DioExceptionType.transformTimeout:
        case DioExceptionType.unknown:
          break;
      }
      return 'The download failed. Tap retry.';
    }
    return 'The download failed. Tap retry.';
  }

  /// Exposed for the test that pins the rule.
  static bool hasFixedRangeForTesting(String url) => _hasFixedRange(url);

  /// True when the URL already names the byte range it will serve.
  static bool _hasFixedRange(String url) {
    final query = Uri.tryParse(url)?.query ?? '';
    if (query.isEmpty) return false;
    for (final pair in query.split('&')) {
      if (pair.split('=').first.toLowerCase() == 'range') return true;
    }
    return false;
  }

  String _partFilePath(DownloadTask task) {
    return '${_tempVideoFilePath(task)}.part';
  }

  Future<void> _executeDownload(String taskId, {Object? claim}) async {
    // A retry passes the claim it already holds; anything else has to take one.
    final ownClaim = claim ?? Object();
    if (claim == null) {
      if (_runningClaims.containsKey(taskId)) return;
      _runningClaims[taskId] = ownClaim;
    }
    final startIdx = _tasks.indexWhere((t) => t.id == taskId);
    if (startIdx == -1) {
      if (identical(_runningClaims[taskId], ownClaim)) {
        _runningClaims.remove(taskId);
      }
      return;
    }

    var task = _tasks[startIdx];
    final cancelToken = CancelToken();
    _activeCancelTokens[taskId] = cancelToken;

    _updateTask(
      taskId,
      (t) => t.copyWith(
        status: DownloadStatus.downloading,
        speedBytesPerSec: 0,
        clearErrorMessage: true,
      ),
    );

    final partPath = _partFilePath(task);
    final partFile = File(partPath);
    await partFile.parent.create(recursive: true);

    RandomAccessFile? raf;
    try {
      // A YouTube video-only URL carries its byte range in the query string
      // (&range=0-913841) and serves exactly that range. Asking for another
      // one with a Range header earns a 403, so such a URL is always fetched
      // whole from zero, never resumed.
      final fixedRange = _hasFixedRange(task.url);
      var existingBytes = fixedRange
          ? 0
          : (await partFile.exists() ? await partFile.length() : 0);
      if (fixedRange && await partFile.exists()) {
        await partFile.delete();
      }

      final response = await _dio.get<ResponseBody>(
        task.url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: <String, dynamic>{
            ...task.headers,
            if (existingBytes > 0 && !fixedRange)
              'Range': 'bytes=$existingBytes-',
          },
          validateStatus: (s) => s != null && (s == 200 || s == 206 || s == 416),
        ),
      );

      if (response.statusCode == 416 && existingBytes > 0 && !fixedRange) {
        await partFile.delete();
        return await _retryFromZero(taskId, ownClaim);
      }

      final isPartial = response.statusCode == 206 && existingBytes > 0;
      if (!isPartial) {
        existingBytes = 0;
      }

      final contentLength =
          int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
      final totalBytes = isPartial
          ? existingBytes + contentLength
          : (contentLength > 0 ? contentLength : task.totalBytes);

      _updateTask(
        taskId,
        (t) => t.copyWith(
          downloadedBytes: existingBytes,
          totalBytes: totalBytes,
        ),
      );

      raf = await partFile.open(
        mode: isPartial ? FileMode.append : FileMode.write,
      );

      var downloaded = existingBytes;
      var windowStart = DateTime.now();
      var bytesInWindow = 0;
      var lastUiTick = DateTime.now();
      var bytesSinceTick = 0;

      final stream = response.data!.stream;
      await for (final chunk in stream) {
        if (cancelToken.isCancelled) break;

        await raf.writeFrom(chunk);
        downloaded += chunk.length;
        bytesInWindow += chunk.length;
        bytesSinceTick += chunk.length;

        final limitKbps = _settings.speedLimitKbps;
        if (limitKbps > 0) {
          final maxBytesPerQuarterSec = (limitKbps * 1024) ~/ 4;
          if (bytesInWindow >= maxBytesPerQuarterSec) {
            final elapsedMs =
                DateTime.now().difference(windowStart).inMilliseconds;
            if (elapsedMs < 250) {
              await Future<void>.delayed(
                Duration(milliseconds: 250 - elapsedMs),
              );
            }
            windowStart = DateTime.now();
            bytesInWindow = 0;
          }
        }

        final now = DateTime.now();
        final tickMs = now.difference(lastUiTick).inMilliseconds;
        if (tickMs >= 450) {
          final speed = ((bytesSinceTick * 1000) / tickMs).round();
          _updateTask(
            taskId,
            (t) => t.copyWith(
              downloadedBytes: downloaded,
              totalBytes: totalBytes > 0 ? totalBytes : downloaded,
              speedBytesPerSec: speed,
            ),
          );
          lastUiTick = now;
          bytesSinceTick = 0;
        }
      }

      await raf.close();
      raf = null;

      // If the pause landed after the final chunk, every byte is already here.
      // Honouring the cancel now would mark a complete file Paused, and the
      // next resume would ask for a range past EOF, take a 416 and delete it.
      final transferComplete = totalBytes > 0 && downloaded >= totalBytes;
      if (cancelToken.isCancelled && !transferComplete) {
        return;
      }

      final intermediatePath = _tempVideoFilePath(task);
      final destFile = File(intermediatePath);
      if (await destFile.exists()) {
        await destFile.delete();
      }
      await partFile.rename(intermediatePath);

      if (task.requiresAudioExtraction) {
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.extractingAudio,
            downloadedBytes: downloaded,
            totalBytes: totalBytes > 0 ? totalBytes : downloaded,
            speedBytesPerSec: 0,
          ),
        );
        await _audioExtractor.extractAudio(
          inputVideoPath: intermediatePath,
          outputAudioPath: task.savePath,
        );
        try {
          await File(intermediatePath).delete();
        } catch (_) {}

        final extractedSize = await File(task.savePath).length();
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.completed,
            downloadedBytes: extractedSize,
            totalBytes: extractedSize,
            speedBytesPerSec: 0,
          ),
        );
      } else {
        final finalSize = await File(task.savePath).length();
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.completed,
            downloadedBytes: finalSize,
            totalBytes: finalSize,
            speedBytesPerSec: 0,
          ),
        );
      }
      await _saveTasks();
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        // Paused or canceled cleanly; leave status as updated by caller.
      } else {
        await _discardExtractionSource(task);
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            speedBytesPerSec: 0,
            errorMessage: _friendlyError(e),
            // A 403/404/410 here is the media host refusing a dead link, and
            // a connection error is the network; both are classified so the
            // card says which one it was instead of falling back to unknown.
            failureCause: classifyDownloadFailure(e),
          ),
        );
        await _saveTasks();
      }
    } catch (e) {
      await _discardExtractionSource(task);
      _updateTask(
        taskId,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          speedBytesPerSec: 0,
          errorMessage: _friendlyError(e),
          failureCause: classifyDownloadFailure(e),
        ),
      );
      await _saveTasks();
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      // A 416 retry has already replaced this token with the retried attempt's
      // own token; only drop the entry while it is still ours, or pause and
      // cancel can no longer reach the transfer that is running.
      if (identical(_activeCancelTokens[taskId], cancelToken)) {
        _activeCancelTokens.remove(taskId);
      }
      // Only the frame that still owns the claim releases it; a 416 retry has
      // already handed it on, so the retried attempt keeps the slot.
      if (identical(_runningClaims[taskId], ownClaim)) {
        _runningClaims.remove(taskId);
      }
      unawaited(_pumpQueue());
    }
  }

  /// A failed or abandoned audio extraction leaves the full video it was
  /// pulling audio from. Nothing else reports or deletes it, because storage
  /// stats only walk completed tasks.
  Future<void> _discardExtractionSource(DownloadTask task) async {
    if (!task.requiresAudioExtraction) return;
    try {
      final source = File(_tempVideoFilePath(task));
      if (await source.exists()) await source.delete();
    } catch (_) {}
  }

  Future<void> _retryFromZero(String taskId, Object claim) async {
    _updateTask(
      taskId,
      (t) => t.copyWith(downloadedBytes: 0),
    );
    // Re-enter with the claim we still hold, so the retry is not refused by
    // the guard that stops a second writer, and the slot stays occupied.
    await _executeDownload(taskId, claim: claim);
  }

  void _updateTask(String taskId, DownloadTask Function(DownloadTask) update) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    _tasks[idx] = update(_tasks[idx]);
    _notifyCoalesced();
  }

  /// One notification per [_notifyWindow] while transfers are running, so a
  /// 450ms progress tick and a dozen queued tasks do not each redraw the app.
  void _notifyCoalesced() {
    if (_notifyTimer != null) return;
    _notifyTimer = Timer(_notifyWindow, () {
      _notifyTimer = null;
      notifyListeners();
    });
  }

  /// Drops the oldest finished downloads past the cap. Called after load and
  /// after a task completes, so the saved list cannot grow without bound.
  void _pruneCompleted() {
    var completed = _tasks
        .where((t) => t.status == DownloadStatus.completed)
        .length;
    if (completed <= _maxPersistedCompleted) return;
    for (var i = 0; i < _tasks.length && completed > _maxPersistedCompleted;) {
      if (_tasks[i].status == DownloadStatus.completed) {
        _tasks.removeAt(i);
        completed--;
      } else {
        i++;
      }
    }
  }

  /// Coalesces the encode-and-write of the task list. Structural changes that
  /// a user just made still await [_saveTasks] directly.
  void _scheduleSave() {
    if (_saveQueued) return;
    _saveQueued = true;
    _saveTimer = Timer(_saveDebounce, () {
      _saveQueued = false;
      _saveTimer = null;
      unawaited(_saveTasks());
    });
  }

  Future<void> _saveTasks() async {
    final encoded = jsonEncode(_tasks.map((t) => t.toJson()).toList());
    await _prefs?.setString(_keyTasks, encoded);
  }

  Future<({int totalBytes, int totalCount})> computeStorageStats() async {
    var totalBytes = 0;
    var totalCount = 0;

    for (final task in _tasks) {
      if (task.status != DownloadStatus.completed) continue;
      var size = task.totalBytes;
      try {
        final f = File(task.savePath);
        if (await f.exists()) {
          size = await f.length();
        }
      } catch (_) {}
      totalBytes += size;
      totalCount++;
    }
    return (totalBytes: totalBytes, totalCount: totalCount);
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    if (_saveQueued) {
      _saveQueued = false;
      _saveTimer?.cancel();
      unawaited(_saveTasks());
    }
    _connectivitySub?.cancel();
    for (final token in _activeCancelTokens.values) {
      token.cancel('Disposed');
    }
    super.dispose();
  }
}
