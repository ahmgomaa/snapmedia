import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
import '../l10n/l10n.dart';
import 'directional_icon.dart';
import 'media_thumbnail.dart';

/// The mini player strip above the bottom bar. Same behaviour as before, laid
/// out to the app's spacing: still, title, one transport row, a thin progress
/// line under the top hairline.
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
    final l10n = context.l10n;

    return Material(
      color: theme.cardColor,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: theme.dividerColor)),
        ),
        child: InkWell(
          onTap: onExpand,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The progress line is the only part that follows the position, so
              // the rest of the strip does not rebuild while playing.
              ValueListenableBuilder<Duration>(
                valueListenable: player.positionListenable,
                builder: (context, position, _) {
                  return ValueListenableBuilder<Duration>(
                    valueListenable: player.durationListenable,
                    builder: (context, duration, _) {
                      final durationMs = duration.inMilliseconds;
                      final progress = durationMs > 0
                          ? (position.inMilliseconds / durationMs)
                              .clamp(0.0, 1.0)
                          : 0.0;
                      return LinearProgressIndicator(
                        value: player.isLoading ? null : progress,
                        minHeight: 2.5,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        valueColor:
                            const AlwaysStoppedAnimation(AppTheme.primaryRed),
                      );
                    },
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.space12,
                  AppTheme.space8,
                  AppTheme.space4,
                  AppTheme.space8,
                ),
                child: Row(
                  children: [
                    MediaThumbnail(
                      thumbnailUrl: item.thumbnailUrl,
                      isAudio: item.isAudio,
                      width: 44,
                      height: 44,
                      borderRadius: AppTheme.radiusSm,
                    ),
                    const SizedBox(width: AppTheme.space12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: player.isPlayingListenable,
                      builder: (context, isPlaying, _) {
                        return IconButton(
                          tooltip: isPlaying ? l10n.pause : l10n.play,
                          onPressed: player.togglePlayPause,
                          icon: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          color: AppTheme.primaryRed,
                        );
                      },
                    ),
                    if (player.hasNext)
                      IconButton(
                        tooltip: l10n.next,
                        onPressed: player.playNext,
                        icon: const DirectionalIcon(Icons.skip_next_rounded),
                      ),
                    IconButton(
                      tooltip: l10n.closePlayer,
                      onPressed: player.stopAndClose,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: theme.colorScheme.onSurfaceVariant,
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
