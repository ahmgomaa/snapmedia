import 'package:material_ui/material_ui.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';
import 'text_isolation.dart';

/// A download in the queue or in the library, with the state it is really in:
/// how far along it is, how fast it is going, how long is left, or why it
/// stopped. Nothing here is decorative; every value comes from [task].
class DownloadTaskCard extends StatelessWidget {
  const DownloadTaskCard({
    super.key,
    required this.task,
    this.onPlay,
    this.onTogglePause,
    this.onCancel,
    this.showActions = true,
  });

  final DownloadTask task;
  final VoidCallback? onPlay;
  final VoidCallback? onTogglePause;
  final VoidCallback? onCancel;
  final bool showActions;

  bool get _isActive =>
      task.status == DownloadStatus.downloading ||
      task.status == DownloadStatus.queued ||
      task.status == DownloadStatus.waitingForWifi ||
      task.status == DownloadStatus.paused ||
      task.status == DownloadStatus.extractingAudio ||
      task.status == DownloadStatus.failed;

  String get _percentLabel {
    if (task.status == DownloadStatus.completed) return '100%';
    if (task.totalBytes <= 0) return '';
    return '${(task.progress * 100).round()}%';
  }

  /// Time left, computed from the bytes still to fetch and the current rate.
  String? get _etaLabel {
    if (task.status != DownloadStatus.downloading) return null;
    if (task.speedBytesPerSec <= 0 || task.totalBytes <= 0) return null;
    final remaining = task.totalBytes - task.downloadedBytes;
    if (remaining <= 0) return null;
    final seconds = remaining / task.speedBytesPerSec;
    if (seconds < 1) return 'under a second left';
    if (seconds < 60) return '${seconds.round()}s left';
    if (seconds < 3600) return '${(seconds / 60).round()} min left';
    return '${(seconds / 3600).toStringAsFixed(1)} h left';
  }

  String get _statusLine {
    switch (task.status) {
      case DownloadStatus.queued:
        return 'Waiting in queue';
      case DownloadStatus.waitingForWifi:
        return 'Waiting for Wi-Fi';
      case DownloadStatus.downloading:
        final parts = <String>[
          if (_percentLabel.isNotEmpty) _percentLabel,
          FormatUtils.formatSpeed(task.speedBytesPerSec),
          ?_etaLabel,
        ];
        return isolateLtr(parts.join('  •  '));
      case DownloadStatus.paused:
        return 'Paused';
      case DownloadStatus.extractingAudio:
        return 'Converting to audio';
      case DownloadStatus.completed:
        return isolateLtr(
          'Saved  •  ${FormatUtils.formatBytes(task.totalBytes)}',
        );
      case DownloadStatus.failed:
        return task.errorMessage?.trim().isNotEmpty == true
            ? task.errorMessage!
            : 'Download failed';
    }
  }

  Color _statusColor(ThemeData theme) {
    // The dark-mode green and gold are bright accents: on a white card they
    // land at about 1.7:1, so light mode gets deeper variants of the same hue.
    final isDark = theme.brightness == Brightness.dark;
    switch (task.status) {
      case DownloadStatus.failed:
        return theme.colorScheme.error;
      case DownloadStatus.completed:
        return isDark ? AppTheme.successGreen : AppTheme.successGreenLight;
      case DownloadStatus.paused:
      case DownloadStatus.waitingForWifi:
        return isDark ? AppTheme.accentGold : AppTheme.accentGoldDeep;
      default:
        return theme.textTheme.bodySmall?.color ??
            theme.colorScheme.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isExtracting = task.status == DownloadStatus.extractingAudio;
    final isDone = task.status == DownloadStatus.completed;
    final statusColor = _statusColor(theme);

    final body = Padding(
      padding: const EdgeInsets.all(AppTheme.space12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MediaThumbnail(
            thumbnailUrl: task.thumbnailUrl,
            isAudio: task.isAudio,
            width: 64,
            height: 46,
            borderRadius: AppTheme.radiusSm,
          ),
          const SizedBox(width: AppTheme.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.mediaTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 3),
                // The size is short and the label is not: let the label give
                // way, so "59.0 MB" is never cut to "59.0 ...".
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        task.formatLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (!isDone && task.totalBytes > 0) ...[
                      Text('  •  ', style: theme.textTheme.bodySmall),
                      Text(
                        isolateLtr(FormatUtils.formatBytes(task.totalBytes)),
                        maxLines: 1,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppTheme.space8),
                if (isExtracting || task.totalBytes > 0 || isDone)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                    child: LinearProgressIndicator(
                      value: isExtracting ? null : task.progress,
                      minHeight: 5,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        task.status == DownloadStatus.failed
                            ? theme.colorScheme.error
                            : isDone
                                ? AppTheme.successGreen
                                : AppTheme.primaryRed,
                      ),
                    ),
                  ),
                const SizedBox(height: 5),
                Text(
                  _statusLine,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          if (showActions) ...[
            const SizedBox(width: AppTheme.space4),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isDone && onPlay != null)
                  IconButton(
                    tooltip: 'Play',
                    onPressed: onPlay,
                    icon: const Icon(Icons.play_arrow_rounded),
                    color: theme.colorScheme.primary,
                  ),
                // Converting audio is not pausable or resumable: the
                // manager's resumeTask returns straight away for it, so an
                // enabled Resume here would be a control that does nothing.
                if (_isActive &&
                    task.status != DownloadStatus.extractingAudio &&
                    onTogglePause != null)
                  IconButton(
                    tooltip: switch (task.status) {
                      DownloadStatus.downloading => 'Pause',
                      DownloadStatus.queued ||
                      DownloadStatus.waitingForWifi =>
                        'Pause',
                      DownloadStatus.failed => 'Try again',
                      _ => 'Resume',
                    },
                    onPressed: onTogglePause,
                    icon: Icon(
                      task.status == DownloadStatus.downloading ||
                              task.status == DownloadStatus.queued ||
                              task.status == DownloadStatus.waitingForWifi
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    color: theme.colorScheme.primary,
                  ),
                if (_isActive && onCancel != null)
                  IconButton(
                    tooltip: 'Cancel download',
                    onPressed: onCancel,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.gutter,
        vertical: AppTheme.space4,
      ),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          onTap: isDone ? onPlay : null,
          child: body,
        ),
      ),
    );
  }
}
