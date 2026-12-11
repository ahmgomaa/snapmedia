import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import '../models/download_task.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';
import 'text_isolation.dart';
import '../l10n/l10n.dart';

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
  String? _etaLabel(AppLocalizations l10n) {
    if (task.status != DownloadStatus.downloading) return null;
    if (task.speedBytesPerSec <= 0 || task.totalBytes <= 0) return null;
    final remaining = task.totalBytes - task.downloadedBytes;
    if (remaining <= 0) return null;
    final seconds = remaining / task.speedBytesPerSec;
    if (seconds < 1) return l10n.etaUnderSecond;
    if (seconds < 60) return l10n.etaSeconds('${seconds.round()}');
    if (seconds < 3600) return l10n.etaMinutes('${(seconds / 60).round()}');
    return l10n.etaHours((seconds / 3600).toStringAsFixed(1));
  }

  String _statusLine(AppLocalizations l10n) {
    switch (task.status) {
      case DownloadStatus.queued:
        return l10n.statusWaitingInQueue;
      case DownloadStatus.waitingForWifi:
        return l10n.statusWaitingForWifi;
      case DownloadStatus.downloading:
        final parts = <String>[
          if (_percentLabel.isNotEmpty) _percentLabel,
          FormatUtils.formatSpeed(task.speedBytesPerSec),
          ?_etaLabel(l10n),
        ];
        return isolateLtr(parts.join('  •  '));
      case DownloadStatus.paused:
        return l10n.statusPaused;
      case DownloadStatus.extractingAudio:
        return l10n.statusConvertingAudio;
      case DownloadStatus.completed:
        return l10n.savedWithSize(
          isolateLtr(
            FormatUtils.formatBytes(task.totalBytes, unknown: l10n.unknownSize),
          ),
        );
      case DownloadStatus.failed:
        // The engine records where a transfer stopped and what stopped it.
        // That sentence is the fact; the cause-based line is only for a
        // failure the engine could not name.
        final reason = task.errorMessage?.trim() ?? '';
        if (reason.isNotEmpty) return reason;
        return failureMessage(
          l10n,
          task.failureCause ?? FailureCause.unknown,
        );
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
                  _statusLine(context.l10n),
                  maxLines: task.status == DownloadStatus.failed ? 4 : 2,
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
                if (task.status == DownloadStatus.failed &&
                    (task.errorMessage?.trim().isNotEmpty ?? false))
                  IconButton(
                    tooltip: 'Copy error details',
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: task.errorMessage!.trim()),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    color: theme.colorScheme.error,
                  ),
                if (isDone && onPlay != null)
                  IconButton(
                    tooltip: context.l10n.play,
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
                      DownloadStatus.downloading => context.l10n.pause,
                      DownloadStatus.queued ||
                      DownloadStatus.waitingForWifi =>
                        context.l10n.pause,
                      DownloadStatus.failed => context.l10n.tryAgain,
                      _ => context.l10n.resume,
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
                    tooltip: context.l10n.cancelDownload,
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
