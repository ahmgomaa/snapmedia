import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'text_isolation.dart';

/// Seek bar for the player.
///
/// The thumb follows the finger while dragging and only asks for a single seek
/// when the drag ends, so a drag across the bar costs one platform seek instead
/// of one per frame. It rebuilds on its own: the player publishes the position
/// separately from the rest of its state.
class PlaybackSeekBar extends StatefulWidget {
  const PlaybackSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.enabled = true,
    this.activeColor = AppTheme.primaryRed,
    this.trackColor = Colors.white24,
    this.labelColor = Colors.white70,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final bool enabled;
  final Color activeColor;
  final Color trackColor;
  final Color labelColor;

  @override
  State<PlaybackSeekBar> createState() => _PlaybackSeekBarState();
}

class _PlaybackSeekBarState extends State<PlaybackSeekBar> {
  /// Where the finger is, in milliseconds, while a drag is in progress.
  double? _dragMs;

  @override
  void didUpdateWidget(PlaybackSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      // A new track must not inherit a half-finished drag.
      _dragMs = null;
      return;
    }
    final drag = _dragMs;
    if (drag != null) {
      // Once the player has actually moved to the drop point, let it drive the
      // thumb again.
      final delta = (widget.position.inMilliseconds - drag).abs();
      if (delta <= 750) _dragMs = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;
    final hasDuration = totalMs > 0;
    final maxMs = hasDuration ? totalMs.toDouble() : 1.0;
    final shownMs =
        (_dragMs ?? widget.position.inMilliseconds.toDouble()).clamp(0.0, maxMs);
    final shown = Duration(milliseconds: shownMs.round());
    final canSeek = widget.enabled && hasDuration;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: widget.activeColor,
            inactiveTrackColor: widget.trackColor,
            thumbColor: widget.activeColor,
            overlayColor: widget.activeColor.withValues(alpha: 0.18),
            trackHeight: 3.5,
          ),
          child: Slider(
            key: const Key('playback_seek_bar'),
            value: shownMs,
            min: 0,
            max: maxMs,
            onChanged: canSeek ? (value) => setState(() => _dragMs = value) : null,
            onChangeEnd: canSeek
                ? (value) {
                    setState(() => _dragMs = value);
                    widget.onSeek(Duration(milliseconds: value.round()));
                  }
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isolateLtr(FormatUtils.formatDurationFromDuration(shown)),
                key: const Key('playback_position_label'),
                style: TextStyle(color: widget.labelColor, fontSize: 12),
              ),
              Text(
                isolateLtr(
                  FormatUtils.formatDurationFromDuration(widget.duration),
                ),
                key: const Key('playback_duration_label'),
                style: TextStyle(color: widget.labelColor, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
