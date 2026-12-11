import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../l10n/l10n.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
import '../widgets/directional_icon.dart';
import '../widgets/audio_artwork_card.dart';
import '../widgets/playback_seek_bar.dart';
import '../widgets/queue_sheet.dart';
import '../widgets/text_isolation.dart';

class FullPlayerScreen extends StatefulWidget {
  const FullPlayerScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const FullPlayerScreen(),
      ),
    );
  }

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  static const List<double> _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  bool _isLandscape = false;

  Future<void> _toggleOrientation() async {
    setState(() => _isLandscape = !_isLandscape);
    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  @override
  void dispose() {
    if (_isLandscape) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
    super.dispose();
  }

  void _minimizeAndClose(PlayerControllerService player) {
    player.minimize();
    Navigator.of(context).pop();
  }

  /// Why the current file cannot play, in the reader's language. The player
  /// reports the reason as a kind, so the wording lives here with the rest of
  /// the text.
  String _failureMessage(BuildContext context, PlayerControllerService player) {
    final l10n = context.l10n;
    switch (player.failure) {
      case PlaybackFailure.stillDownloading:
        final percent = player.downloadPercent;
        return percent > 0
            ? l10n.stillDownloadingPercent(isolateLtr('$percent'))
            : l10n.stillDownloading;
      case PlaybackFailure.downloadFailed:
        return l10n.downloadIncomplete;
      case PlaybackFailure.missingFile:
        return l10n.fileMissing;
      case PlaybackFailure.noFileForDownload:
        return l10n.noFileForDownload;
      case PlaybackFailure.fileUnreadable:
        return l10n.fileUnreadable;
      case PlaybackFailure.playerError:
        return l10n.playbackFailed;
      case PlaybackFailure.none:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final player = context.watch<PlayerControllerService>();
    final item = player.currentItem;

    if (item == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text(
            l10n.noMediaSelected,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }

    final controller = player.controller;
    final initialized = controller != null && controller.value.isInitialized;
    final showVideo = !item.isAudio && initialized;
    // With nothing playable there is nothing to transport either; the card in
    // the middle carries the ways out (try again, next).
    final canTransport = player.errorMessage == null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _minimizeAndClose(player);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0C10),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: l10n.minimizeToMiniPlayer,
            onPressed: () => _minimizeAndClose(player),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          actions: [
            if (player.queue.length > 1)
              IconButton(
                tooltip: l10n.queueTitle,
                onPressed: () => QueueSheet.show(context),
                icon: const Icon(Icons.queue_music_rounded),
              ),
            IconButton(
              tooltip: l10n.toggleRotation,
              onPressed: _toggleOrientation,
              icon: Icon(
                _isLandscape
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: player.isLoading
                      ? const CircularProgressIndicator(color: AppTheme.primaryRed)
                      : player.errorMessage != null
                          ? _PlaybackProblem(
                              message: _failureMessage(context, player),
                              canRetry: player.failure !=
                                  PlaybackFailure.stillDownloading,
                              onRetry: player.retry,
                              canSkipNext: player.hasNext,
                              onSkipNext: player.playNext,
                            )
                          : showVideo
                              ? AspectRatio(
                                  aspectRatio: controller.value.aspectRatio > 0
                                      ? controller.value.aspectRatio
                                      : 16 / 9,
                                  child: VideoPlayer(controller),
                                )
                              : AudioArtworkCard(
                                  thumbnailUrl: item.thumbnailUrl,
                                  isPlaying: player.isPlaying,
                                  title: item.title,
                                ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  children: [
                    // Only this subtree rebuilds while the position moves.
                    ValueListenableBuilder<Duration>(
                      valueListenable: player.positionListenable,
                      builder: (context, position, _) {
                        return ValueListenableBuilder<Duration>(
                          valueListenable: player.durationListenable,
                          builder: (context, duration, _) {
                            // The bar enables itself once the length is known,
                            // which is the point where seeking means something.
                            return PlaybackSeekBar(
                              position: position,
                              duration: duration,
                              onSeek: player.seekTo,
                            );
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: l10n.loop,
                          onPressed: canTransport ? player.toggleLoop : null,
                          icon: Icon(
                            Icons.repeat_rounded,
                            color: !canTransport
                                ? Colors.white24
                                : player.isLooping
                                    ? AppTheme.accentGold
                                    : Colors.white54,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.previous,
                          onPressed:
                              player.hasPrevious ? player.playPrevious : null,
                          icon: DirectionalIcon(
                            Icons.skip_previous_rounded,
                            color: player.hasPrevious
                                ? Colors.white
                                : Colors.white24,
                            size: 30,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.rewind10s,
                          onPressed: canTransport
                              ? () => player.seekRelative(
                                    const Duration(seconds: -10),
                                  )
                              : null,
                          icon: DirectionalIcon(
                            Icons.replay_10_rounded,
                            color:
                                canTransport ? Colors.white : Colors.white24,
                            size: 30,
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: canTransport
                                ? AppTheme.primaryRed
                                : AppTheme.darkSurfaceVariant,
                            shape: BoxShape.circle,
                          ),
                          child: ValueListenableBuilder<bool>(
                            valueListenable: player.isPlayingListenable,
                            builder: (context, isPlaying, _) {
                              return IconButton(
                                iconSize: 36,
                                color: canTransport
                                    ? Colors.white
                                    : Colors.white38,
                                tooltip: isPlaying ? l10n.pause : l10n.play,
                                onPressed: canTransport
                                    ? player.togglePlayPause
                                    : null,
                                icon: Icon(
                                  isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                              );
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.forward10s,
                          onPressed: canTransport
                              ? () => player.seekRelative(
                                    const Duration(seconds: 10),
                                  )
                              : null,
                          icon: DirectionalIcon(
                            Icons.forward_10_rounded,
                            color:
                                canTransport ? Colors.white : Colors.white24,
                            size: 30,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.next,
                          onPressed: player.hasNext ? player.playNext : null,
                          icon: DirectionalIcon(
                            Icons.skip_next_rounded,
                            color:
                                player.hasNext ? Colors.white : Colors.white24,
                            size: 30,
                          ),
                        ),
                        PopupMenuButton<double>(
                          key: const Key('playback_speed_menu'),
                          tooltip: l10n.playbackSpeed,
                          initialValue: player.playbackSpeed,
                          enabled: canTransport,
                          onSelected: player.setPlaybackSpeed,
                          itemBuilder: (_) => _speeds
                              .map(
                                (speed) => PopupMenuItem<double>(
                                  value: speed,
                                  child: Text(
                                    speed == 1.0
                                        ? l10n.speedNormal
                                        : isolateLtr('${speed}x'),
                                  ),
                                ),
                              )
                              .toList(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            child: Text(
                              isolateLtr('${player.playbackSpeed}x'),
                              style: TextStyle(
                                color: canTransport
                                    ? AppTheme.accentGold
                                    : Colors.white38,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (player.hasNext)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          l10n.upNext(
                            player.queue[player.currentIndex + 1].title,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaybackProblem extends StatelessWidget {
  const _PlaybackProblem({
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.canSkipNext,
    required this.onSkipNext,
  });

  final String message;
  final bool canRetry;
  final Future<void> Function() onRetry;
  final bool canSkipNext;
  final Future<void> Function() onSkipNext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 44,
            color: AppTheme.accentGold,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (canRetry)
                OutlinedButton.icon(
                  onPressed: () => onRetry(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.tryAgain),
                ),
              if (canRetry && canSkipNext) const SizedBox(width: 12),
              if (canSkipNext)
                TextButton.icon(
                  onPressed: () => onSkipNext(),
                  icon: const DirectionalIcon(Icons.skip_next_rounded, size: 18),
                  label: Text(l10n.next),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AudioVisualizerCard extends StatelessWidget {
  const AudioArtworkCard({
    required this.thumbnailUrl,
    required this.isPlaying,
    required this.title,
  });

  final String thumbnailUrl;
  final bool isPlaying;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 210,
          height: 210,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isPlaying ? AppTheme.accentGold : Colors.white24,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryRed.withValues(alpha: 0.25),
                blurRadius: 32,
                spreadRadius: 4,
              ),
            ],
          ),
          child: MediaThumbnail(
            thumbnailUrl: thumbnailUrl,
            isAudio: true,
            width: 210,
            height: 210,
            borderRadius: 105,
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
