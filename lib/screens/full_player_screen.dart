import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/media_thumbnail.dart';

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
  static const List<double> _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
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

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerControllerService>();
    final item = player.currentItem;

    if (item == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('No media selected', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    final controller = player.controller;
    final initialized = controller != null && controller.value.isInitialized;
    final duration = player.duration;
    final position = player.position;
    final maxMs = duration.inMilliseconds > 0 ? duration.inMilliseconds : 1;
    final currentMs = position.inMilliseconds.clamp(0, maxMs);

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
            tooltip: 'Minimize to Mini-Player',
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
            IconButton(
              tooltip: 'Toggle rotation',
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
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                player.errorMessage!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            )
                          : (item.isAudio || !initialized)
                              ? _AudioVisualizerCard(
                                  thumbnailUrl: item.thumbnailUrl,
                                  isPlaying: player.isPlaying,
                                  title: item.title,
                                )
                              : AspectRatio(
                                  aspectRatio: controller.value.aspectRatio > 0
                                      ? controller.value.aspectRatio
                                      : 16 / 9,
                                  child: VideoPlayer(controller),
                                ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppTheme.primaryRed,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: AppTheme.primaryRed,
                        trackHeight: 3.5,
                      ),
                      child: Slider(
                        value: currentMs.toDouble(),
                        min: 0,
                        max: maxMs.toDouble(),
                        onChanged: initialized
                            ? (v) => player.seekTo(
                                  Duration(milliseconds: v.round()),
                                )
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            FormatUtils.formatDurationFromDuration(position),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            FormatUtils.formatDurationFromDuration(duration),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Loop and speed sit on their own row: five transport
                    // targets plus these two needed 342dp in a 328dp column at
                    // 360dp wide, so they wrapped and squeezed the play button.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: 'Loop',
                          onPressed: player.toggleLoop,
                          icon: Icon(
                            Icons.repeat_rounded,
                            color: player.isLooping
                                ? AppTheme.accentGold
                                : Colors.white54,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            final idx = _speeds.indexOf(player.playbackSpeed);
                            final next = _speeds[(idx + 1) % _speeds.length];
                            player.setPlaybackSpeed(next);
                          },
                          child: Text(
                            '${player.playbackSpeed}x',
                            style: const TextStyle(
                              color: AppTheme.accentGold,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTheme.space4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          tooltip: 'Previous',
                          onPressed:
                              player.hasPrevious ? player.playPrevious : null,
                          icon: const Icon(
                            Icons.skip_previous_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Rewind 10s',
                          onPressed: () =>
                              player.seekRelative(const Duration(seconds: -10)),
                          icon: const Icon(
                            Icons.replay_10_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                        Container(
                          decoration: const BoxDecoration(
                            color: AppTheme.primaryRed,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            iconSize: 36,
                            color: Colors.white,
                            onPressed: player.togglePlayPause,
                            icon: Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Forward 10s',
                          onPressed: () =>
                              player.seekRelative(const Duration(seconds: 10)),
                          icon: const Icon(
                            Icons.forward_10_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next',
                          onPressed: player.hasNext ? player.playNext : null,
                          icon: const Icon(
                            Icons.skip_next_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ],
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

class _AudioVisualizerCard extends StatelessWidget {
  const _AudioVisualizerCard({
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
