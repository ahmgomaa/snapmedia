import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'file_sort.dart';
import 'media_thumbnail.dart';
import 'text_isolation.dart';

enum _RowAction { play, share, delete }

/// One finished file in My Files. Shows what the file actually is (kind, size,
/// date), plays on a tap, and becomes a checkbox while a selection is running.
class FileListItem extends StatelessWidget {
  const FileListItem({
    super.key,
    required this.task,
    required this.selecting,
    required this.selected,
    this.onTap,
    this.onLongPress,
    this.onPlay,
    this.onShare,
    this.onDelete,
  });

  final DownloadTask task;

  /// True while the screen is in multi-select, which changes what a tap means.
  final bool selecting;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPlay;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final kind = fileKindOf(task);
    final size = FormatUtils.formatBytes(task.totalBytes, unknown: l10n.unknownSize);

    return Semantics(
      selected: selecting ? selected : null,
      button: true,
      label: '${task.mediaTitle}, ${kind.label(l10n)}, $size',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.gutter,
            vertical: AppTheme.space8,
          ),
          child: Row(
            children: [
              if (selecting)
                Padding(
                  padding: const EdgeInsets.only(right: AppTheme.space8),
                  child: Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.textTheme.bodySmall?.color,
                    size: 22,
                  ),
                ),
              MediaThumbnail(
                thumbnailUrl: task.thumbnailUrl,
                isAudio: kind == FileKind.audio,
                width: 68,
                height: 44,
                borderRadius: AppTheme.radiusSm,
              ),
              const SizedBox(width: AppTheme.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.mediaTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${kind.label(l10n)} • $size • '
                      '${isolateLtr(l10n.fileDate(task.createdAt.toLocal()))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!selecting)
                PopupMenuButton<_RowAction>(
                  tooltip: l10n.fileActions(task.mediaTitle),
                  onSelected: (action) {
                    switch (action) {
                      case _RowAction.play:
                        onPlay?.call();
                      case _RowAction.share:
                        onShare?.call();
                      case _RowAction.delete:
                        onDelete?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _RowAction.play,
                      child: Text(l10n.play),
                    ),
                    PopupMenuItem(
                      value: _RowAction.share,
                      child: Text(l10n.shareSelection),
                    ),
                    PopupMenuItem(
                      value: _RowAction.delete,
                      child: Text(l10n.deleteSelection),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
