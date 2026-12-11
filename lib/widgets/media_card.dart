import 'package:material_ui/material_ui.dart';
import '../models/media_item.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'media_thumbnail.dart';

class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.item,
    required this.onTapPlay,
    required this.onTapDownload,
  });

  final MediaItem item;
  final VoidCallback onTapPlay;
  final VoidCallback onTapDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final durationText = FormatUtils.formatDuration(item.durationSeconds);
    final viewsText = FormatUtils.formatCount(item.viewCount);
    final hasHd = item.formats.any((f) => f.qualityBadge == 'HD');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.dividerColor.withValues(alpha: 0.12),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapPlay,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MediaThumbnail(
                    thumbnailUrl: item.thumbnailUrl,
                    isAudio: item.isAudioOnly,
                    borderRadius: 0,
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.68),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            item.sourceName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (hasHd || item.isAudioOnly) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: item.isAudioOnly
                                  ? AppTheme.accentGold
                                  : AppTheme.primaryRed,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.isAudioOnly ? 'AUDIO' : 'HD',
                              style: TextStyle(
                                color: item.isAudioOnly
                                    ? Colors.black
                                    : Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (durationText.isNotEmpty)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          durationText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            item.author,
                            if (viewsText.isNotEmpty) viewsText,
                          ].join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.textTheme.bodySmall?.color
                                ?.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: AppTheme.primaryRed.withValues(alpha: 0.14),
                    shape: const CircleBorder(),
                    child: IconButton(
                      key: Key('download_btn_${item.id}'),
                      tooltip: 'Download',
                      onPressed: onTapDownload,
                      icon: const Icon(
                        Icons.arrow_downward_rounded,
                        color: AppTheme.primaryRed,
                      ),
                    ),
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
