import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
import 'media_thumbnail.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.onExpand,
  });

  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerControllerService>();
    final item = player.currentItem;
    if (!player.isMinimized || item == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final durationMs = player.duration.inMilliseconds;
    final positionMs = player.position.inMilliseconds;
    final progress = durationMs > 0
        ? (positionMs / durationMs).clamp(0.0, 1.0)
        : 0.0;

    return Material(
      color: theme.cardColor,
      elevation: 6,
      child: InkWell(
        onTap: onExpand,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: player.isLoading ? null : progress,
              minHeight: 2.5,
              backgroundColor: theme.dividerColor.withValues(alpha: 0.15),
              valueColor: const AlwaysStoppedAnimation(AppTheme.primaryRed),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  MediaThumbnail(
                    thumbnailUrl: item.thumbnailUrl,
                    isAudio: item.isAudio,
                    width: 48,
                    height: 36,
                    borderRadius: 8,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color
                                ?.withValues(alpha: 0.68),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: player.isPlaying ? 'Pause' : 'Play',
                    onPressed: player.togglePlayPause,
                    icon: Icon(
                      player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  if (player.hasNext)
                    IconButton(
                      tooltip: 'Next',
                      onPressed: player.playNext,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                  IconButton(
                    tooltip: 'Close player',
                    onPressed: player.stopAndClose,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
