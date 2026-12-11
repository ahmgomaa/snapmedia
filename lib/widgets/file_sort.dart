import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';

/// What kind of file a finished download is, from the fields the model already
/// carries: a photo is an image, a track is audio, everything else plays as
/// video. One place decides that, so the chips, the row label and the sort all
/// agree.
enum FileKind { video, audio, photo }

FileKind fileKindOf(DownloadTask task) {
  if (task.isImage) return FileKind.photo;
  if (task.isAudio) return FileKind.audio;
  return FileKind.video;
}

extension FileKindLabel on FileKind {
  String label(AppLocalizations l10n) => switch (this) {
        FileKind.video => l10n.fileKindVideo,
        FileKind.audio => l10n.fileKindAudio,
        FileKind.photo => l10n.fileKindPhoto,
      };

  /// The word the filter chips and the empty states use, so a chip and the
  /// state it leads to never disagree.
  String pluralLabel(AppLocalizations l10n) => switch (this) {
        FileKind.video => l10n.filterVideo,
        FileKind.audio => l10n.filterAudio,
        FileKind.photo => l10n.filterPhotos,
      };
}

/// The orders the library can be put in. Each one has a single direction,
/// stated on the sheet, so picking a sort never needs a second question.
enum FileSortField { date, size, name, type }

extension FileSortFieldLabel on FileSortField {
  String label(AppLocalizations l10n) => switch (this) {
        FileSortField.date => l10n.sortByDate,
        FileSortField.size => l10n.sortBySize,
        FileSortField.name => l10n.sortByName,
        FileSortField.type => l10n.sortByType,
      };

  String detail(AppLocalizations l10n) => switch (this) {
        FileSortField.date => l10n.sortDateDetail,
        FileSortField.size => l10n.sortSizeDetail,
        FileSortField.name => l10n.sortNameDetail,
        FileSortField.type => l10n.sortTypeDetail,
      };

  IconData get icon => switch (this) {
        FileSortField.date => Icons.schedule_rounded,
        FileSortField.size => Icons.data_usage_rounded,
        FileSortField.name => Icons.sort_by_alpha_rounded,
        FileSortField.type => Icons.category_outlined,
      };
}

/// Where the chosen order is kept. SharedPreferences, so it survives a
/// restart, and one key, so there is one truth about it.
const String fileSortPrefsKey = 'snapmedia_files_sort';

FileSortField fileSortFromStorage(String? stored) {
  for (final field in FileSortField.values) {
    if (field.name == stored) return field;
  }
  return FileSortField.date;
}

int _kindRank(DownloadTask task) => fileKindOf(task).index;

/// Orders two finished downloads. The comparison is total: equal keys fall
/// back to the title and then the id, so the same list always comes out in the
/// same order instead of depending on how the queue happened to be stored.
int compareDownloadTasks(DownloadTask a, DownloadTask b, FileSortField field) {
  final byField = switch (field) {
    FileSortField.date => b.createdAt.compareTo(a.createdAt),
    FileSortField.size => _sizeOf(b).compareTo(_sizeOf(a)),
    FileSortField.name => 0,
    FileSortField.type => _kindRank(a).compareTo(_kindRank(b)),
  };
  if (byField != 0) return byField;

  final byName = a.mediaTitle.toLowerCase().compareTo(b.mediaTitle.toLowerCase());
  if (byName != 0) return byName;
  return a.id.compareTo(b.id);
}

/// A finished file's size on disk is the whole file; [DownloadTask.totalBytes]
/// is what the server announced. Falling back to it keeps a row readable when
/// the announcement was missing.
int _sizeOf(DownloadTask task) =>
    task.downloadedBytes > task.totalBytes ? task.downloadedBytes : task.totalBytes;

/// The sheet that changes the order. It returns the field that was picked, or
/// null when the sheet was dismissed, and does not write anything itself.
class FileSortSheet extends StatelessWidget {
  const FileSortSheet({super.key, required this.current});

  final FileSortField current;

  static Future<FileSortField?> show(
    BuildContext context, {
    required FileSortField current,
  }) {
    return showModalBottomSheet<FileSortField>(
      context: context,
      showDragHandle: true,
      builder: (_) => FileSortSheet(current: current),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter,
              0,
              AppTheme.gutter,
              AppTheme.space8,
            ),
            child: Text(
              l10n.sortFilesTitle,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          for (final field in FileSortField.values)
            ListTile(
              leading: Icon(field.icon),
              title: Text(field.label(l10n)),
              subtitle: Text(field.detail(l10n)),
              trailing: field == current
                  ? const Icon(Icons.check_rounded, color: AppTheme.primaryRed)
                  : null,
              selected: field == current,
              onTap: () => Navigator.of(context).pop(field),
            ),
          const SizedBox(height: AppTheme.space8),
        ],
      ),
    );
  }
}
