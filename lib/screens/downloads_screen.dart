import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../l10n/failure_messages.dart';
import '../models/failure_cause.dart';
import '../l10n/l10n.dart';
import '../services/download_manager_service.dart';
import '../services/extractor_service.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/media_thumbnail.dart';
import '../widgets/text_isolation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/empty_state.dart';
import '../widgets/file_action_bar.dart';
import '../widgets/file_list_item.dart';
import '../widgets/file_share.dart';
import '../widgets/file_sort.dart';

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
  static const int _libraryTab = 1;

  /// Selects the ids, not the tasks: a progress tick changes no id, so this
  /// screen rebuilds when the queue changes and not once per progress window.
  static const String _idSeparator = '\u0001';

  /// Where the ids of engine files the user removed from the list are kept.
  /// The engine still has the file and its record, so without this the row
  /// would come back on the next refresh.
  static const String _hiddenEnginePrefsKey = 'snapmedia_files_hidden_engine';

  /// How long a delete can be taken back. Long enough to notice the row went,
  /// short enough that the file does not linger.
  static const Duration _undoWindow = Duration(seconds: 5);

  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  FileSortField _sort = FileSortField.date;
  FileKind? _kindFilter;
  String _query = '';
  bool _searching = false;

  /// Ids, so a rebuilt row does not need an identity to compare.
  final Set<String> _selectedIds = <String>{};

  /// Files the user deleted while the undo window is open. They are already
  /// gone from the list; the files themselves go when the window closes.
  final Set<String> _pendingDeleteIds = <String>{};

  /// Finished files the native engine downloaded, which live in the public
  /// Downloads folder and are not in the manager at all.
  List<DownloadTask> _engineFiles = const [];
  final Set<String> _hiddenEngineIds = <String>{};

  /// Held so [dispose] can finish a pending delete without a context.
  DownloadManagerService? _manager;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    unawaited(_restoreSort());
    unawaited(_restoreHiddenEngineFiles());
    unawaited(_loadEngineFiles());
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    // Leaving with an undo window open keeps the delete the user asked for.
    unawaited(_commitPendingDelete());
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.index == _libraryTab) {
      // The engine's history changes while the app runs, so opening the
      // library is a good moment to look again.
      unawaited(_loadEngineFiles());
      return;
    }
    // Search and selection are about the library; carrying them to the queue
    // tab would leave a bar at the bottom of a list it does not act on.
    if (_searching || _selectedIds.isNotEmpty) {
      setState(() {
        _searching = false;
        _query = '';
        _searchController.clear();
        _selectedIds.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = context.read<DownloadManagerService>();
    _manager = manager;
    final activeTasks = _tasksFrom(
      manager,
      context.select<DownloadManagerService, String>((m) =>
          m.activeQueueTasks.map((t) => t.id).join(_idSeparator)),
    );
    final completed = _tasksFrom(
      manager,
      context.select<DownloadManagerService, String>((m) =>
          m.completedTasks.map((t) => t.id).join(_idSeparator)),
    );
    final library = _visibleLibrary(completed);

    return Scaffold(
      appBar: _buildAppBar(
        context,
        library,
        activeCount: activeTasks.length,
        completedCount: completed.length,
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDownloadingTab(context, manager, activeTasks),
          _buildLibraryTab(context, library),
        ],
      ),
      bottomNavigationBar: _selectedIds.isEmpty
          ? null
          : FileActionBar(
              selectedCount: _selectedIds.length,
              onShare: _shareSelection,
              onDelete: _deleteSelection,
            ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    List<DownloadTask> library, {
    required int activeCount,
    required int completedCount,
  }) {
    final l10n = context.l10n;
    final selecting = _selectedIds.isNotEmpty;

    return AppBar(
      leading: selecting
          ? IconButton(
              tooltip: l10n.stopSelecting,
              onPressed: () => setState(_selectedIds.clear),
              icon: const Icon(Icons.close_rounded),
            )
          : _searching
              ? IconButton(
                  tooltip: l10n.closeSearch,
                  onPressed: _closeSearch,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
      title: _searching
          ? _buildSearchField(context)
          : Text(
              l10n.myFilesTitle,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
      actions: [
        if (selecting)
          IconButton(
            tooltip: l10n.selectEveryFile,
            onPressed: () =>
                setState(() => _selectedIds.addAll(library.map((t) => t.id))),
            icon: const Icon(Icons.select_all_rounded),
          )
        else if (!_searching) ...[
          IconButton(
            tooltip: l10n.searchDownloads,
            onPressed: _openSearch,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: l10n.sortByField(_sort.label(l10n).toLowerCase()),
            onPressed: _pickSort,
            icon: const Icon(Icons.sort_rounded),
          ),
        ],
      ],
      bottom: TabBar(
        controller: _tabController,
        indicatorColor: Theme.of(context).colorScheme.primary,
        labelColor: Theme.of(context).colorScheme.primary,
        tabs: [
          Tab(text: l10n.downloadingTab(activeCount)),
          Tab(text: l10n.downloadedTab(completedCount)),
        ],
      ),
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final l10n = context.l10n;
    return TextField(
      controller: _searchController,
      focusNode: _searchFocus,
      autofocus: true,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: l10n.searchDownloads,
        border: InputBorder.none,
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: l10n.clearSearch,
                onPressed: () {
                  _searchController.clear();
                  _onQueryChanged('');
                },
                icon: const Icon(Icons.clear_rounded),
              ),
      ),
      onChanged: _onQueryChanged,
    );
  }

  void _openSearch() {
    setState(() {
      _searching = true;
      // Search only ever narrows the library, so it opens where it acts.
      _tabController.index = _libraryTab;
    });
  }

  void _closeSearch() {
    setState(() {
      _searching = false;
      _query = '';
      _searchController.clear();
    });
    _searchFocus.unfocus();
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      // A file the search hides is not something the bar should still act on.
      _pruneSelectionToVisible();
    });
  }

  void _pruneSelectionToVisible() {
    final manager = _manager;
    if (manager == null || _selectedIds.isEmpty) return;
    final visible = _visibleLibrary(manager.completedTasks)
        .map((task) => task.id)
        .toSet();
    _selectedIds.removeWhere((id) => !visible.contains(id));
  }

  /// Reads the engine's own history and folds it into the library. Cheap and
  /// safe to repeat: it only replaces the list it owns.
  Future<void> _loadEngineFiles() async {
    final service = context.read<ExtractorService>();
    final files = await service.recentDownloads();
    if (!mounted) return;
    setState(() => _engineFiles = files);
  }

  Future<void> _restoreHiddenEngineFiles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_hiddenEnginePrefsKey);
      if (!mounted || stored == null || stored.isEmpty) return;
      setState(() => _hiddenEngineIds.addAll(stored));
    } catch (_) {
      // Nothing stored yet is the normal first run.
    }
  }

  Future<void> _persistHiddenEngineFiles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _hiddenEnginePrefsKey,
        _hiddenEngineIds.toList(),
      );
    } catch (_) {
      // The list still holds for this session.
    }
  }

  Future<void> _restoreSort() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final restored = fileSortFromStorage(prefs.getString(fileSortPrefsKey));
      if (!mounted || restored == _sort) return;
      setState(() => _sort = restored);
    } catch (_) {
      // No stored order is not a failure: newest first is the default.
    }
  }

  Future<void> _pickSort() async {
    final picked = await FileSortSheet.show(context, current: _sort);
    if (picked == null) return;
    await _setSort(picked);
  }

  Future<void> _setSort(FileSortField field) async {
    if (field == _sort) return;
    setState(() => _sort = field);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(fileSortPrefsKey, field.name);
    } catch (_) {
      // The choice still holds for this session.
    }
  }

  void _setKindFilter(FileKind? kind) {
    setState(() {
      _kindFilter = kind;
      _pruneSelectionToVisible();
    });
  }

  /// Every id in [key], in the order the manager gave them. Built from one map
  /// so a long library does not look each id up in the whole list.
  List<DownloadTask> _tasksFrom(DownloadManagerService manager, String key) {
    if (key.isEmpty) return const [];
    final byId = {for (final task in manager.allTasks) task.id: task};
    return key
        .split(_idSeparator)
        .map((id) => byId[id])
        .whereType<DownloadTask>()
        .toList();
  }

  /// The library as the current search, filter and order leave it: the
  /// manager's own files plus whatever the native engine saved, with a file
  /// that appears in both shown once.
  List<DownloadTask> _visibleLibrary(List<DownloadTask> all) {
    final query = _query.trim().toLowerCase();
    final filter = _kindFilter;
    final merged = <DownloadTask>[...all];
    final paths = {for (final task in all) task.savePath.toLowerCase()};
    for (final task in _engineFiles) {
      if (_hiddenEngineIds.contains(task.id)) continue;
      if (!paths.add(task.savePath.toLowerCase())) continue;
      merged.add(task);
    }

    final visible = merged.where((task) {
      if (_pendingDeleteIds.contains(task.id)) return false;
      if (filter != null && fileKindOf(task) != filter) return false;
      if (query.isEmpty) return true;
      return task.mediaTitle.toLowerCase().contains(query) ||
          task.container.toLowerCase().contains(query) ||
          task.sourceName.toLowerCase().contains(query);
    }).toList();
    visible.sort((a, b) => compareDownloadTasks(a, b, _sort));
    return visible;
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

  Widget _buildLibraryTab(BuildContext context, List<DownloadTask> files) {
    final l10n = context.l10n;
    final totalBytes = files.fold<int>(
      0,
      (sum, task) =>
          sum + (task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes),
    );

    return Column(
      children: [
        _buildFilterRow(context),
        if (files.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.filesSummary(
                      files.length,
                      FormatUtils.formatBytes(totalBytes,
                          unknown: l10n.unknownSize),
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_query.trim().isNotEmpty)
                  TextButton(
                    onPressed: _closeSearch,
                    child: Text(l10n.clearSearch),
                  ),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: files.isEmpty
              ? _buildLibraryEmpty(context)
              : _buildFileList(context, files),
        ),
      ],
    );
  }

  Widget _buildFilterRow(BuildContext context) {
    final l10n = context.l10n;
    final options = <(String, FileKind?)>[
      (l10n.filterAll, null),
      for (final kind in FileKind.values) (kind.pluralLabel(l10n), kind),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 8),
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(option.$1),
                selected: _kindFilter == option.$2,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _kindFilter == option.$2 ? Colors.white : null,
                ),
                onSelected: (_) => _setKindFilter(option.$2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLibraryEmpty(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim();
    if (query.isNotEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: l10n.noSearchResults(query),
        message: l10n.noSearchResultsBody,
        actionLabel: l10n.clearSearch,
        onAction: _closeSearch,
      );
    }

    final kind = _kindFilter;
    if (kind != null) {
      return EmptyState(
        icon: Icons.filter_alt_off_rounded,
        title: l10n.noKindFiles(kind.pluralLabel(l10n)),
        message: l10n.noKindFilesBody(kind.label(l10n)),
        actionLabel: l10n.showEveryFile,
        onAction: () => _setKindFilter(null),
      );
    }

    return EmptyState(
      icon: Icons.folder_open_rounded,
      title: l10n.noFilesYet,
      message: l10n.noFilesYetBody,
    );
  }

  /// Lazy on purpose: a library of a thousand files builds the rows on screen
  /// and nothing else.
  Widget _buildFileList(BuildContext context, List<DownloadTask> files) {
    return RefreshIndicator(
      onRefresh: _loadEngineFiles,
      child: ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final task = files[index];
        final selecting = _selectedIds.isNotEmpty;
        return FileListItem(
          key: ValueKey('file_${task.id}'),
          task: task,
          selecting: selecting,
          selected: _selectedIds.contains(task.id),
          onTap: () => selecting
              ? _toggleSelection(task.id)
              : widget.onPlayTask(task, files),
          onLongPress: () => _startSelection(task.id),
          onPlay: () => widget.onPlayTask(task, files),
          onShare: () => unawaited(FileShare.shareTasks(context, [task])),
          onDelete: () => unawaited(_deleteTasks([task])),
        );
        },
      ),
    );
  }

  // ------------------------------------------------------------- selection

  void _toggleSelection(String id) {
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _startSelection(String id) {
    setState(() => _selectedIds.add(id));
  }

  /// Resolves a selection across both sources: a row can come from the
  /// manager or from the engine's own history.
  List<DownloadTask> _selectedTasks(DownloadManagerService manager) {
    final byId = <String, DownloadTask>{
      for (final task in manager.allTasks) task.id: task,
      for (final task in _engineFiles) task.id: task,
    };
    return _selectedIds
        .map((id) => byId[id])
        .whereType<DownloadTask>()
        .toList();
  }

  Future<void> _shareSelection() async {
    final manager = _manager;
    if (manager == null) return;
    final tasks = _selectedTasks(manager);
    if (tasks.isEmpty) return;
    await FileShare.shareTasks(context, tasks);
    if (!mounted) return;
    setState(_selectedIds.clear);
  }

  Future<void> _deleteSelection() async {
    final manager = _manager;
    if (manager == null) return;
    await _deleteTasks(_selectedTasks(manager));
  }

  /// Takes the files out of the list at once and out of the app when the undo
  /// window closes. Undo restores the rows, and it can, because nothing is
  /// touched until the window runs out.
  ///
  /// A file the native engine published to the public Downloads folder is not
  /// the manager's to delete, so those rows leave the list and the file stays
  /// on the phone; the snackbar says so.
  Future<void> _deleteTasks(List<DownloadTask> tasks) async {
    final manager = _manager;
    if (manager == null || tasks.isEmpty) return;
    final l10n = context.l10n;

    // An earlier window closes now, so Undo always refers to what is on
    // screen rather than to a batch the user has already forgotten.
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (!mounted) return;

    final managed = <DownloadTask>[];
    final fromEngine = <DownloadTask>[];
    for (final task in tasks) {
      if (manager.taskById(task.id) != null) {
        managed.add(task);
      } else {
        fromEngine.add(task);
      }
    }

    final ids = [for (final task in tasks) task.id];
    setState(() {
      _pendingDeleteIds.addAll(ids);
      _hiddenEngineIds.addAll(fromEngine.map((task) => task.id));
      _selectedIds.clear();
    });
    if (fromEngine.isNotEmpty) unawaited(_persistHiddenEngineFiles());

    final label = fromEngine.isEmpty
        ? (tasks.length == 1
            ? l10n.deletedFile(tasks.first.mediaTitle)
            : l10n.deletedFiles(tasks.length))
        : (tasks.length == 1
            ? l10n.removedFromLibrary(tasks.first.mediaTitle)
            : l10n.removedFromLibraryMany(tasks.length));

    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(label),
        duration: _undoWindow,
        // A SnackBar with an action persists by default; this one is a window
        // that has to close, or the file would never leave the disk.
        persist: false,
        action: SnackBarAction(label: l10n.undoDelete, onPressed: _undoDelete),
      ),
    );
    final reason = await controller.closed;
    if (reason == SnackBarClosedReason.action) return;
    await _commitDelete(
      ids,
      managedIds: [for (final task in managed) task.id],
    );
  }

  void _undoDelete() {
    if (!mounted) return;
    final ids = _pendingDeleteIds.toList();
    setState(() {
      _pendingDeleteIds.clear();
      _hiddenEngineIds.removeAll(ids);
    });
    if (ids.isNotEmpty) unawaited(_persistHiddenEngineFiles());
  }

  /// Deletes one batch and only that batch, so a second delete arriving while
  /// this one is still on screen cannot commit the wrong files.
  Future<void> _commitDelete(
    List<String> ids, {
    List<String> managedIds = const [],
  }) async {
    for (final id in ids) {
      _pendingDeleteIds.remove(id);
    }
    final manager = _manager;
    if (manager == null) return;
    for (final id in managedIds) {
      await manager.cancelAndDeleteTask(id);
    }
  }

  /// What [dispose] uses: everything still waiting on an undo window is a
  /// delete the user already asked for.
  Future<void> _commitPendingDelete() async {
    if (_pendingDeleteIds.isEmpty) return;
    final manager = _manager;
    final ids = _pendingDeleteIds.toList();
    await _commitDelete(
      ids,
      managedIds: [
        for (final id in ids)
          if (manager?.taskById(id) != null) id,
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
