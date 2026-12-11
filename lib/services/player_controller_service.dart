import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import '../models/download_task.dart';
import 'playback_notification_service.dart';
import 'playback_position_store.dart';

class NowPlayingItem {
  const NowPlayingItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.thumbnailUrl,
    required this.sourceUrlOrPath,
    required this.isLocalFile,
    required this.isAudio,
    this.downloadTask,
  });

  final String id;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final String sourceUrlOrPath;
  final bool isLocalFile;
  final bool isAudio;
  final DownloadTask? downloadTask;
}

/// Why the current item cannot play.
enum PlaybackFailure {
  none,

  /// The downloaded file is not on the device any more.
  missingFile,

  /// The download has no file path at all.
  noFileForDownload,

  /// The file is there but cannot be opened.
  fileUnreadable,

  /// The download has not finished, so there is nothing complete to play.
  stillDownloading,

  /// The download stopped with an error.
  downloadFailed,

  /// The decoder rejected the file.
  playerError,
}

/// Owns playback: the decoder, the queue, the resume point for each file, the
/// speed, and the system media notification.
///
/// The position changes many times a second, so it is published through its own
/// [positionListenable] rather than through [notifyListeners]. Everything that
/// only shows time listens to that and nothing else.
class PlayerControllerService extends ChangeNotifier with WidgetsBindingObserver {
  PlayerControllerService({
    PlaybackPositionStore? positionStore,
    PlaybackNotificationService? notificationService,
    bool observeLifecycle = true,
    bool usePlatformPlayer = true,
  })  : _positions = positionStore ?? PlaybackPositionStore(),
        _notification = notificationService ?? PlaybackNotificationService(),
        _usePlatformPlayer = usePlatformPlayer && !_isTestRunner {
    _notification.bind(
      onControl: _onNotificationControl,
      onSeek: seekTo,
    );
    if (observeLifecycle) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _observesLifecycle = true;
      } catch (_) {
        // No binding here (plain Dart tests); lifecycle handling can still be
        // driven directly through [handleAppLifecycleState].
      }
    }
  }

  /// How often the resume point is written while playing.
  static const Duration _saveInterval = Duration(seconds: 5);

  final PlaybackPositionStore _positions;
  final PlaybackNotificationService _notification;
  final bool _usePlatformPlayer;

  bool _observesLifecycle = false;

  VideoPlayerController? _controller;
  NowPlayingItem? _currentItem;
  List<NowPlayingItem> _queue = const <NowPlayingItem>[];
  int _currentIndex = 0;

  bool _isMinimized = false;
  bool _isLoading = false;
  bool _isLooping = false;
  bool _isPlaying = false;
  double _playbackSpeed = 1.0;
  PlaybackFailure _failure = PlaybackFailure.none;
  String? _errorMessage;

  /// Set when the app backgrounded a video, so returning can resume it.
  bool _pausedByLifecycle = false;

  /// Guards against re-entering the end-of-file path from several ticks.
  bool _advancing = false;

  Duration _lastSavedPosition = Duration.zero;

  final ValueNotifier<Duration> positionListenable =
      ValueNotifier<Duration>(Duration.zero);
  final ValueNotifier<Duration> durationListenable =
      ValueNotifier<Duration>(Duration.zero);
  final ValueNotifier<bool> isPlayingListenable = ValueNotifier<bool>(false);

  VideoPlayerController? get controller => _controller;
  NowPlayingItem? get currentItem => _currentItem;
  List<NowPlayingItem> get queue => List<NowPlayingItem>.unmodifiable(_queue);
  int get currentIndex => _currentIndex;

  bool get isMinimized => _isMinimized && _currentItem != null;
  bool get isLoading => _isLoading;
  bool get isLooping => _isLooping;
  bool get isPlaying => _isPlaying;
  double get playbackSpeed => _playbackSpeed;
  PlaybackFailure get failure => _failure;

  /// How far along the download of the current item is, 0 to 100.
  int get downloadPercent {
    final task = _currentItem?.downloadTask;
    if (task == null) return 0;
    return (task.progress * 100).round();
  }
  String? get errorMessage => _errorMessage;

  Duration get position => positionListenable.value;
  Duration get duration => durationListenable.value;

  bool get hasNext => _currentIndex < _queue.length - 1;
  bool get hasPrevious => _currentIndex > 0;

  @visibleForTesting
  bool get observesLifecycle => _observesLifecycle;

  /// True when leaving the app should pause the current item. Audio keeps
  /// playing behind the media notification; video pauses and resumes on return.
  @visibleForTesting
  bool get pausesInBackground => _currentItem != null && !_currentItem!.isAudio;

  Future<void> playDownloadedTask(
    DownloadTask task, {
    List<DownloadTask>? playlist,
    bool startMinimized = false,
  }) async {
    final queue = (playlist ?? <DownloadTask>[task])
        .map(_toNowPlaying)
        .toList(growable: false);
    final idx = queue.indexWhere((q) => q.id == task.id);
    await _loadAndPlay(
      _toNowPlaying(task),
      queue: queue.isEmpty ? <NowPlayingItem>[_toNowPlaying(task)] : queue,
      index: idx >= 0 ? idx : 0,
      startMinimized: startMinimized,
    );
  }

  NowPlayingItem _toNowPlaying(DownloadTask task) => NowPlayingItem(
        id: task.id,
        title: task.mediaTitle,
        subtitle: '${task.formatLabel} • Offline',
        thumbnailUrl: task.thumbnailUrl,
        // A MediaStore entry is what opens the file on Android 10 and later;
        // the plain path is only there on older releases.
        sourceUrlOrPath: task.location,
        isLocalFile: true,
        isAudio: task.isAudio,
        downloadTask: task,
      );

  Future<void> _loadAndPlay(
    NowPlayingItem item, {
    required List<NowPlayingItem> queue,
    required int index,
    required bool startMinimized,
  }) async {
    await _rememberPosition();
    await _disposeController();

    _currentItem = item;
    _queue = List<NowPlayingItem>.unmodifiable(queue);
    _currentIndex = index;
    _isMinimized = startMinimized;
    _isLoading = true;
    _isPlaying = false;
    _failure = PlaybackFailure.none;
    _errorMessage = null;
    _lastSavedPosition = Duration.zero;
    positionListenable.value = Duration.zero;
    durationListenable.value = Duration.zero;
    isPlayingListenable.value = false;
    notifyListeners();

    await _notification.hide();

    final problem = _describeProblem(item);
    if (problem != null) {
      _isLoading = false;
      _failure = problem.failure;
      _errorMessage = problem.message;
      notifyListeners();
      return;
    }

    if (!_usePlatformPlayer) {
      // No decoder here: the queue and resume bookkeeping stay usable, and the
      // screens still render against the item that was asked for.
      _isLoading = false;
      notifyListeners();
      return;
    }

    try {
      final controller = item.isLocalFile
          ? _localController(item.sourceUrlOrPath)
          : VideoPlayerController.networkUrl(Uri.parse(item.sourceUrlOrPath));
      _controller = controller;
      controller.addListener(_onControllerTick);

      await controller.initialize();
      if (!identical(_controller, controller)) {
        // Another item was opened while this one was initialising.
        await controller.dispose();
        return;
      }

      await controller.setLooping(_isLooping);
      await controller.setPlaybackSpeed(_playbackSpeed);

      final resumeAt = await resumePointFor(item, controller.value.duration);
      if (resumeAt > Duration.zero) {
        await controller.seekTo(resumeAt);
      }
      await controller.play();

      _isLoading = false;
      _isPlaying = true;
      durationListenable.value = controller.value.duration;
      positionListenable.value = controller.value.position;
      isPlayingListenable.value = true;
      _lastSavedPosition = controller.value.position;
      _syncNotification();
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _isPlaying = false;
      _failure = PlaybackFailure.playerError;
      _errorMessage = 'This file could not be played. $e';
      notifyListeners();
    }
  }

  static bool get _isTestRunner =>
      Platform.environment.containsKey('FLUTTER_TEST');

  ({PlaybackFailure failure, String message})? _describeProblem(
    NowPlayingItem item,
  ) {
    final task = item.downloadTask;
    if (task != null) {
      switch (task.status) {
        case DownloadStatus.completed:
          break;
        case DownloadStatus.failed:
          return (
            failure: PlaybackFailure.downloadFailed,
            message:
                'This download did not finish. Resume it from My Files to play it.',
          );
        case DownloadStatus.queued:
        case DownloadStatus.waitingForWifi:
        case DownloadStatus.downloading:
        case DownloadStatus.paused:
        case DownloadStatus.extractingAudio:
          final percent = (task.progress * 100).round();
          return (
            failure: PlaybackFailure.stillDownloading,
            message: percent > 0
                ? 'Still downloading ($percent%). It plays once the download finishes.'
                : 'Still downloading. It plays once the download finishes.',
          );
      }
    }

    if (!item.isLocalFile) return null;

    final path = item.sourceUrlOrPath;
    if (path.isEmpty) {
      return (
        failure: PlaybackFailure.noFileForDownload,
        message: 'This download has no file on the device.',
      );
    }
    // A content:// entry is a MediaStore record, not a path: there is no file
    // to stat here, and the engine only records one it has just published. If
    // it has gone, the decoder says so when it opens it.
    if (path.startsWith('content://')) return null;
    try {
      if (!File(path).existsSync()) {
        return (
          failure: PlaybackFailure.missingFile,
          message:
              'The file is missing from this device. It may have been deleted or moved.',
        );
      }
    } catch (e) {
      return (
        failure: PlaybackFailure.fileUnreadable,
        message: 'The file could not be opened. $e',
      );
    }
    return null;
  }

  /// A local item is a file path on older releases and a MediaStore entry on
  /// newer ones, and the two open differently.
  static VideoPlayerController _localController(String location) {
    if (location.startsWith('content://')) {
      return VideoPlayerController.contentUri(Uri.parse(location));
    }
    return VideoPlayerController.file(File(location));
  }

  static String _positionKey(NowPlayingItem item) => item.isLocalFile
      ? PlaybackPositionStore.keyForLocalFile(item.sourceUrlOrPath)
      : PlaybackPositionStore.keyForStream(item.id);

  @visibleForTesting
  Future<Duration> resumePointFor(NowPlayingItem item, Duration total) async {
    await _positions.ensureLoaded();
    final saved = _positions.positionFor(_positionKey(item));
    if (saved == null) return Duration.zero;
    if (total <= Duration.zero) return Duration.zero;
    if (saved >= total - PlaybackPositionStore.endTolerance) {
      await _positions.clear(_positionKey(item));
      return Duration.zero;
    }
    return saved;
  }

  Future<void> _rememberPosition() async {
    final item = _currentItem;
    if (item == null || _controller == null) return;
    final total = durationListenable.value;
    final at = positionListenable.value;
    if (total <= Duration.zero) return;
    if (at == _lastSavedPosition) return;
    _lastSavedPosition = at;
    await _positions.save(_positionKey(item), position: at, duration: total);
  }

  void _onControllerTick() {
    final controller = _controller;
    if (controller == null) return;
    _applyValue(controller.value);
  }

  void _applyValue(VideoPlayerValue value) {
    if (value.hasError) {
      _failure = PlaybackFailure.playerError;
      _errorMessage = value.errorDescription ?? 'Playback stopped unexpectedly.';
      _isPlaying = false;
      isPlayingListenable.value = false;
      notifyListeners();
      return;
    }

    if (positionListenable.value != value.position) {
      positionListenable.value = value.position;
    }
    if (durationListenable.value != value.duration) {
      durationListenable.value = value.duration;
    }
    if (isPlayingListenable.value != value.isPlaying) {
      isPlayingListenable.value = value.isPlaying;
      _isPlaying = value.isPlaying;
      _syncNotification();
      notifyListeners();
    }

    _savePositionIfDue(value);

    final finished = value.isCompleted ||
        (value.duration > Duration.zero &&
            !value.isPlaying &&
            value.position >= value.duration - const Duration(milliseconds: 300));
    if (finished && !_isLooping) {
      _onReachedEnd();
    }
  }

  void _savePositionIfDue(VideoPlayerValue value) {
    final item = _currentItem;
    if (item == null || value.duration <= Duration.zero) return;
    if ((value.position - _lastSavedPosition).abs() < _saveInterval) return;
    _lastSavedPosition = value.position;
    unawaited(
      _positions.save(
        _positionKey(item),
        position: value.position,
        duration: value.duration,
      ),
    );
  }

  void _onReachedEnd() {
    if (_advancing || _currentItem == null) return;
    unawaited(_advanceAfterEnd());
  }

  Future<void> _advanceAfterEnd() async {
    _advancing = true;
    try {
      final finishedItem = _currentItem;
      if (finishedItem != null) {
        await _positions.clear(_positionKey(finishedItem));
      }

      // A queue built from the file list can contain a file that has since been
      // deleted; step over those instead of stopping on a broken entry.
      for (var next = _currentIndex + 1; next < _queue.length; next++) {
        if (_describeProblem(_queue[next]) == null) {
          await _loadAndPlay(
            _queue[next],
            queue: _queue,
            index: next,
            startMinimized: _isMinimized,
          );
          return;
        }
      }

      _isPlaying = false;
      isPlayingListenable.value = false;
      await _notification.hide();
      notifyListeners();
    } finally {
      _advancing = false;
    }
  }

  Future<void> togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
      unawaited(_rememberPosition());
    } else {
      await ctrl.play();
    }
    _isPlaying = ctrl.value.isPlaying;
    isPlayingListenable.value = _isPlaying;
    _syncNotification();
    notifyListeners();
  }

  Future<void> seekTo(Duration target) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final total = ctrl.value.duration;
    var clamped = target;
    if (clamped < Duration.zero) clamped = Duration.zero;
    if (total > Duration.zero && clamped > total) clamped = total;
    await ctrl.seekTo(clamped);
    positionListenable.value = clamped;
    _lastSavedPosition = clamped;
    final item = _currentItem;
    if (item != null && total > Duration.zero) {
      unawaited(
        _positions.save(
          _positionKey(item),
          position: clamped,
          duration: total,
        ),
      );
    }
    notifyListeners();
  }

  Future<void> seekRelative(Duration delta) => seekTo(position + delta);

  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed;
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setPlaybackSpeed(speed);
    }
    notifyListeners();
  }

  Future<void> toggleLoop() async {
    _isLooping = !_isLooping;
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setLooping(_isLooping);
    }
    notifyListeners();
  }

  Future<void> playNext() async {
    if (!hasNext) return;
    final nextIdx = _currentIndex + 1;
    await _loadAndPlay(
      _queue[nextIdx],
      queue: _queue,
      index: nextIdx,
      startMinimized: _isMinimized,
    );
  }

  Future<void> playPrevious() async {
    if (!hasPrevious) return;
    final prevIdx = _currentIndex - 1;
    await _loadAndPlay(
      _queue[prevIdx],
      queue: _queue,
      index: prevIdx,
      startMinimized: _isMinimized,
    );
  }

  /// Jumps to a position in the queue, used by the queue screen.
  Future<void> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (index == _currentIndex) return;
    await _loadAndPlay(
      _queue[index],
      queue: _queue,
      index: index,
      startMinimized: _isMinimized,
    );
  }

  /// Drops one entry from the queue without touching the file on disk.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final removed = _queue[index];
    if (_queue.length == 1) {
      await stopAndClose();
      return;
    }

    final updated = List<NowPlayingItem>.from(_queue)..removeAt(index);
    var newIndex = _currentIndex;
    if (index < _currentIndex) {
      newIndex = _currentIndex - 1;
    } else if (index == _currentIndex) {
      newIndex = index.clamp(0, updated.length - 1);
    }

    _queue = List<NowPlayingItem>.unmodifiable(updated);
    if (index == _currentIndex) {
      await _loadAndPlay(
        updated[newIndex],
        queue: _queue,
        index: newIndex,
        startMinimized: _isMinimized,
      );
      return;
    }
    _currentIndex = newIndex;
    if (_currentItem != null && _currentItem!.id == removed.id) {
      _currentItem = updated[newIndex];
    }
    notifyListeners();
  }

  /// Retries the item that failed, e.g. after the download finished.
  Future<void> retry() async {
    final item = _currentItem;
    if (item == null) return;
    await _loadAndPlay(
      item,
      queue: _queue,
      index: _currentIndex,
      startMinimized: _isMinimized,
    );
  }

  void minimize() {
    if (_currentItem == null) return;
    _isMinimized = true;
    notifyListeners();
  }

  void expand() {
    if (_currentItem == null) return;
    _isMinimized = false;
    notifyListeners();
  }

  Future<void> stopAndClose() async {
    await _rememberPosition();
    await _disposeController();
    await _notification.hide();
    _currentItem = null;
    _queue = const <NowPlayingItem>[];
    _currentIndex = 0;
    _isMinimized = false;
    _isLoading = false;
    _isPlaying = false;
    _failure = PlaybackFailure.none;
    _errorMessage = null;
    _pausedByLifecycle = false;
    positionListenable.value = Duration.zero;
    durationListenable.value = Duration.zero;
    isPlayingListenable.value = false;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(handleAppLifecycleState(state));
  }

  /// Leaving the app pauses a video and remembers where it stopped. Audio is
  /// left alone: the media notification keeps it running in the foreground.
  @visibleForTesting
  Future<void> handleAppLifecycleState(AppLifecycleState state) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        await _rememberPosition();
        if (pausesInBackground && ctrl.value.isPlaying) {
          _pausedByLifecycle = true;
          await ctrl.pause();
          _isPlaying = false;
          isPlayingListenable.value = false;
          _syncNotification();
          notifyListeners();
        }
        break;
      case AppLifecycleState.resumed:
        if (_pausedByLifecycle) {
          _pausedByLifecycle = false;
          await ctrl.play();
          _isPlaying = true;
          isPlayingListenable.value = true;
          _syncNotification();
          notifyListeners();
        }
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _onNotificationControl(PlaybackControl control) {
    switch (control) {
      case PlaybackControl.play:
        if (!isPlayingListenable.value) unawaited(togglePlayPause());
        break;
      case PlaybackControl.pause:
        if (isPlayingListenable.value) unawaited(togglePlayPause());
        break;
      case PlaybackControl.next:
        unawaited(playNext());
        break;
      case PlaybackControl.previous:
        unawaited(playPrevious());
        break;
      case PlaybackControl.stop:
        unawaited(stopAndClose());
        break;
    }
  }

  void _syncNotification() {
    final item = _currentItem;
    if (item == null || !item.isAudio) {
      unawaited(_notification.hide());
      return;
    }
    unawaited(
      _notification.show(
        title: item.title,
        subtitle: item.subtitle,
        isPlaying: isPlayingListenable.value,
        position: positionListenable.value,
        duration: durationListenable.value,
        canSkipNext: hasNext,
        canSkipPrevious: hasPrevious,
      ),
    );
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_onControllerTick);
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  /// Puts the player into a given state without a decoder, for tests and for
  /// the rendered screenshots.
  @visibleForTesting
  void debugSetProgress({
    Duration? at,
    Duration? total,
    bool? playing,
  }) {
    if (at != null) positionListenable.value = at;
    if (total != null) durationListenable.value = total;
    if (playing != null) {
      isPlayingListenable.value = playing;
      _isPlaying = playing;
    }
    notifyListeners();
  }

  /// Feeds one decoder value through the same path a real tick takes.
  @visibleForTesting
  void debugApplyValue(VideoPlayerValue value) => _applyValue(value);

  @override
  void dispose() {
    if (_observesLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observesLifecycle = false;
    }
    unawaited(_rememberPosition());
    _controller?.removeListener(_onControllerTick);
    _controller?.dispose();
    _controller = null;
    positionListenable.dispose();
    durationListenable.dispose();
    isPlayingListenable.dispose();
    super.dispose();
  }
}
