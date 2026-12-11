import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../services/player_controller_service.dart';
import '../theme/app_theme.dart';
import '../widgets/media_thumbnail.dart';
import '../widgets/text_isolation.dart';

/// The playback queue: what is playing now and what comes after it.
class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const QueueSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final player = context.watch<PlayerControllerService>();
    final theme = Theme.of(context);
    final queue = player.queue;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.space20,
                AppTheme.space16,
                AppTheme.space12,
                AppTheme.space8,
              ),
              child: Row(
                children: [
                  const Icon(Icons.queue_music_rounded,
                      color: AppTheme.accentGold),
                  const SizedBox(width: AppTheme.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.queueTitle,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        if (queue.length > 1)
                          Text(
                            l10n.queueCount(isolateLtr('${queue.length}')),
                            style: theme.textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: queue.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppTheme.space24),
                      child: Text(l10n.queueEmpty),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: queue.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = queue[index];
                        final isCurrent = index == player.currentIndex;
                        return ListTile(
                          key: Key('queue_item_$index'),
                          leading: MediaThumbnail(
                            thumbnailUrl: item.thumbnailUrl,
                            isAudio: item.isAudio,
                            width: 52,
                            height: 40,
                            borderRadius: AppTheme.radiusSm,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  isCurrent ? FontWeight.w800 : FontWeight.w600,
                              color: isCurrent ? AppTheme.primaryRed : null,
                            ),
                          ),
                          subtitle: Text(
                            isCurrent ? l10n.queueNowPlaying : item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            tooltip: l10n.queueRemove,
                            onPressed: () => player.removeFromQueue(index),
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                              size: 20,
                            ),
                          ),
                          onTap: () async {
                            await player.playAt(index);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
