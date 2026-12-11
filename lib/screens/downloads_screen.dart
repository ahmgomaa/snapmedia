import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../l10n/l10n.dart';
import '../services/download_manager_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/media_thumbnail.dart';
import '../widgets/text_isolation.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    required this.onPlayTask,
  });

  final void Function(DownloadTask task, List<DownloadTask> playlist) onPlayTask;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _downloadedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Selects the ids, not the tasks: a progress tick changes no id, so this
  /// screen rebuilds when the queue changes and not once per progress window.
  static const String _idSeparator = '\u0001';

  List<DownloadTask> _tasksFrom(BuildContext context, String key) {
    if (key.isEmpty) return const [];
    final manager = context.read<DownloadManagerService>();
    return key
        .split(_idSeparator)
        .map(manager.taskById)
        .whereType<DownloadTask>()
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final manager = context.read<DownloadManagerService>();
    final activeTasks = _tasksFrom(
      context,
      context.select<DownloadManagerService, String>((m) =>
          m.activeQueueTasks.map((t) => t.id).join(_idSeparator)),
    );
    final completedTasks = _tasksFrom(
      context,
      context.select<DownloadManagerService, String>((m) =>
          m.completedTasks.map((t) => t.id).join(_idSeparator)),
    );
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.myFilesTitle,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Theme.of(context).colorScheme.primary,
          labelColor: Theme.of(context).colorScheme.primary,
          tabs: [
            Tab(text: l10n.downloadingTab(activeTasks.length)),
            Tab(text: l10n.downloadedTab(completedTasks.length)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDownloadingTab(context, manager, activeTasks),
          _buildDownloadedTab(context, manager, completedTasks),
        ],
      ),
    );
  }

  Widget _buildDownloadingTab(
    BuildContext context,
    DownloadManagerService manager,
    List<DownloadTask> tasks,
  ) {
    final l10n = context.l10n;
    if (tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.download_done_rounded,
                  size: 56, color: AppTheme.primaryRed),
              const SizedBox(height: 12),
              Text(
                l10n.noActiveDownloads,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.noActiveDownloadsBody,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
          // The Arabic count and the two bulk actions do not fit one line on a
          // narrow phone, so the count takes what is left and the actions wrap
          // under it instead of running off the edge.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                l10n.itemsInQueue(tasks.length),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: manager.pauseAll,
                    icon: const Icon(Icons.pause_rounded, size: 18),
                    label: Text(l10n.pauseAll),
                  ),
                  TextButton.icon(
                    onPressed: manager.resumeAll,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(l10n.resumeAll),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              return _ActiveDownloadCard(taskId: tasks[index].id);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadedTab(
    BuildContext context,
    DownloadManagerService manager,
    List<DownloadTask> allCompleted,
  ) {
    // A photo is neither a video nor music: without this it showed up under
    // Video, which is where the picker's image posts landed.
    final filtered = allCompleted.where((t) {
      if (_downloadedFilter == 'Video') return !t.isAudio && !t.isImage;
      if (_downloadedFilter == 'Music') return t.isAudio && !t.isImage;
      if (_downloadedFilter == 'Photos') return t.isImage;
      return true;
    }).toList();

    final l10n = context.l10n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 6),
          child: Row(
            children: [
              ('All', l10n.filterAll),
              ('Video', l10n.filterVideo),
              ('Music', l10n.filterMusic),
              ('Photos', l10n.filterPhotos),
            ].map((entry) {
              final (value, label) = entry;
              final selected = _downloadedFilter == value;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : null,
                  ),
                  onSelected: (_) => setState(() => _downloadedFilter = value),
                ),
              );
            }).toList(),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.noOfflineFiles,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final task = filtered[index];
                    return ListTile(
                      leading: MediaThumbnail(
                        thumbnailUrl: task.thumbnailUrl,
                        isAudio: task.isAudio,
                        width: 68,
                        height: 44,
                        borderRadius: 8,
                      ),
                      title: Text(
                        task.mediaTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${task.container.toUpperCase()} • ${FormatUtils.formatBytes(task.totalBytes)}',
                      ),
                      onTap: () => widget.onPlayTask(task, filtered),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'play') {
                            widget.onPlayTask(task, filtered);
                          } else if (action == 'delete') {
                            await manager.cancelAndDeleteTask(task.id);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'play', child: Text(l10n.play)),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(l10n.deleteFile),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ActiveDownloadCard extends StatelessWidget {
  const _ActiveDownloadCard({required this.taskId});

  final String taskId;

  @override
  Widget build(BuildContext context) {
    final task = context.select<DownloadManagerService, DownloadTask?>(
      (manager) => manager.taskById(taskId),
    );
    if (task == null) return const SizedBox.shrink();
    return _ActiveDownloadCardBody(task: task);
  }
}

class _ActiveDownloadCardBody extends StatelessWidget {
  const _ActiveDownloadCardBody({required this.task});

  final DownloadTask task;

  String _statusLabel(AppLocalizations l10n) {
    switch (task.status) {
      case DownloadStatus.queued:
        return l10n.statusQueued;
      case DownloadStatus.waitingForWifi:
        return l10n.statusWaitingForWifi;
      case DownloadStatus.downloading:
        return FormatUtils.formatSpeed(task.speedBytesPerSec);
      case DownloadStatus.paused:
        return l10n.statusPaused;
      case DownloadStatus.extractingAudio:
        return l10n.statusExtractingAudio;
      case DownloadStatus.completed:
        return l10n.statusCompleted;
      case DownloadStatus.failed:
        return failureMessage(l10n, task.failureCause ?? FailureCause.unknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = context.read<DownloadManagerService>();
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final isDownloading = task.status == DownloadStatus.downloading;
    final isExtracting = task.status == DownloadStatus.extractingAudio;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.14)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            MediaThumbnail(
              thumbnailUrl: task.thumbnailUrl,
              isAudio: task.isAudio,
              width: 72,
              height: 48,
              borderRadius: 8,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.mediaTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      // The format label is free text from the site, so it gives
                      // way to the size instead of overflowing the card.
                      Expanded(
                        child: Text(
                          task.formatLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        task.totalBytes > 0
                            ? isolateLtr(
                                '${FormatUtils.formatBytes(task.downloadedBytes, unknown: l10n.unknownSize)} / '
                                '${FormatUtils.formatBytes(task.totalBytes, unknown: l10n.unknownSize)}',
                              )
                            : FormatUtils.formatBytes(
                                task.downloadedBytes,
                                unknown: l10n.unknownSize,
                              ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: isExtracting ? null : task.progress,
                      minHeight: 5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        task.status == DownloadStatus.failed
                            ? Colors.orange
                            : AppTheme.primaryRed,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _statusLabel(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: task.status == DownloadStatus.failed
                          ? Colors.orange
                          : theme.textTheme.bodySmall?.color
                              ?.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (!isExtracting)
              IconButton(
                tooltip: isDownloading ? l10n.pause : l10n.resume,
                onPressed: () {
                  if (isDownloading) {
                    manager.pauseTask(task.id);
                  } else {
                    manager.resumeTask(task.id);
                  }
                },
                icon: Icon(
                  isDownloading
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: AppTheme.primaryRed,
                  size: 30,
                ),
              ),
            IconButton(
              tooltip: l10n.cancel,
              onPressed: () => manager.cancelAndDeleteTask(task.id),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
