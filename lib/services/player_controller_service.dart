import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import '../models/download_task.dart';
import '../models/media_item.dart';

class NowPlayingItem {
  const NowPlayingItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.thumbnailUrl,
    required this.sourceUrlOrPath,
    required this.isLocalFile,
    required this.isAudio,
    this.mediaItem,
    this.downloadTask,
  });

  final String id;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final String sourceUrlOrPath;
  final bool isLocalFile;
  final bool isAudio;
  final MediaItem? mediaItem;
  final DownloadTask? downloadTask;
}

class PlayerControllerService extends ChangeNotifier {
  VideoPlayerController? _controller;
  NowPlayingItem? _currentItem;
  List<NowPlayingItem> _queue = [];
  int _currentIndex = 0;

  bool _isMinimized = false;
  bool _isLoading = false;
  bool _isLooping = false;
  double _playbackSpeed = 1.0;
  String? _errorMessage;

  VideoPlayerController? get controller => _controller;
  NowPlayingItem? get currentItem => _currentItem;
  List<NowPlayingItem> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;

  bool get hasActiveMedia => _currentItem != null;
  bool get isMinimized => _isMinimized && _currentItem != null;
  bool get isLoading => _isLoading;
  bool get isLooping => _isLooping;
  double get playbackSpeed => _playbackSpeed;
  String? get errorMessage => _errorMessage;

  bool get isPlaying => _controller?.value.isPlaying ?? false;
  Duration get position => _controller?.value.position ?? Duration.zero;
  Duration get duration => _controller?.value.duration ?? Duration.zero;

  bool get hasNext => _currentIndex < _queue.length - 1;
  bool get hasPrevious => _currentIndex > 0;

  Future<void> playMediaItem(
    MediaItem item, {
    List<MediaItem>? playlist,
    bool startMinimized = false,
  }) async {
    final streamUrl = item.previewStreamUrl ??
        item.formats
            .where((f) => !f.requiresAudioExtraction)
            .firstOrNull
            ?.url;
    if (streamUrl == null || streamUrl.isEmpty) return;

    final nowPlaying = NowPlayingItem(
      id: item.id,
      title: item.title,
      subtitle: '${item.author} • ${item.sourceName}',
      thumbnailUrl: item.thumbnailUrl,
      sourceUrlOrPath: streamUrl,
      isLocalFile: false,
      isAudio: item.isAudioOnly ||
          streamUrl.toLowerCase().endsWith('.mp3') ||
          streamUrl.toLowerCase().endsWith('.ogg') ||
          streamUrl.toLowerCase().endsWith('.m4a'),
      mediaItem: item,
    );

    final mappedQueue = (playlist ?? [item])
        .where((m) =>
            (m.previewStreamUrl ??
                m.formats
                    .where((f) => !f.requiresAudioExtraction)
                    .firstOrNull
                    ?.url) !=
            null)
        .map((m) {
      final url = m.previewStreamUrl ??
          m.formats.where((f) => !f.requiresAudioExtraction).first.url;
      return NowPlayingItem(
        id: m.id,
        title: m.title,
        subtitle: '${m.author} • ${m.sourceName}',
        thumbnailUrl: m.thumbnailUrl,
        sourceUrlOrPath: url,
        isLocalFile: false,
        isAudio: m.isAudioOnly ||
            url.toLowerCase().endsWith('.mp3') ||
            url.toLowerCase().endsWith('.ogg') ||
            url.toLowerCase().endsWith('.m4a'),
        mediaItem: m,
      );
    }).toList();

    final idx = mappedQueue.indexWhere((q) => q.id == nowPlaying.id);
    await _loadAndPlay(
      nowPlaying,
      queue: mappedQueue.isEmpty ? [nowPlaying] : mappedQueue,
      index: idx >= 0 ? idx : 0,
      startMinimized: startMinimized,
    );
  }

  Future<void> playDownloadedTask(
    DownloadTask task, {
    List<DownloadTask>? playlist,
    bool startMinimized = false,
  }) async {
    NowPlayingItem toItem(DownloadTask t) => NowPlayingItem(
          id: t.id,
          title: t.mediaTitle,
          subtitle: '${t.formatLabel} • Offline',
          thumbnailUrl: t.thumbnailUrl,
          sourceUrlOrPath: t.savePath,
          isLocalFile: true,
          isAudio: t.isAudio,
          downloadTask: t,
        );

    final queue = (playlist ?? [task]).map(toItem).toList();
    final idx = queue.indexWhere((q) => q.id == task.id);
    await _loadAndPlay(
      toItem(task),
      queue: queue,
      index: idx >= 0 ? idx : 0,
      startMinimized: startMinimized,
    );
  }

  Future<void> _loadAndPlay(
    NowPlayingItem item, {
    required List<NowPlayingItem> queue,
    required int index,
    required bool startMinimized,
  }) async {
    _currentItem = item;
    _queue = queue;
    _currentIndex = index;
    _isMinimized = startMinimized;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    await _disposeController();

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    try {
      final controller = item.isLocalFile
          ? VideoPlayerController.file(File(item.sourceUrlOrPath))
          : VideoPlayerController.networkUrl(Uri.parse(item.sourceUrlOrPath));

      _controller = controller;
      controller.addListener(_onControllerTick);

      await controller.initialize();
      await controller.setLooping(_isLooping);
      await controller.setPlaybackSpeed(_playbackSpeed);
      await controller.play();

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'Unable to play media: $e';
      notifyListeners();
    }
  }

  void _onControllerTick() {
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
    } else {
      await ctrl.play();
    }
    notifyListeners();
  }

  Future<void> seekTo(Duration target) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final max = ctrl.value.duration;
    var clamped = target;
    if (clamped < Duration.zero) clamped = Duration.zero;
    if (max > Duration.zero && clamped > max) clamped = max;
    await ctrl.seekTo(clamped);
    notifyListeners();
  }

  Future<void> seekRelative(Duration delta) async {
    await seekTo(position + delta);
  }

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
    await _disposeController();
    _currentItem = null;
    _queue = [];
    _currentIndex = 0;
    _isMinimized = false;
    _isLoading = false;
    _errorMessage = null;
    notifyListeners();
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

  @override
  void dispose() {
    _controller?.removeListener(_onControllerTick);
    _controller?.dispose();
    super.dispose();
  }
}
