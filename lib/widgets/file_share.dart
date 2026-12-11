import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/l10n.dart';
import '../models/download_task.dart';
import '../services/saved_file_service.dart';
import 'file_sort.dart';

/// Hands finished files to the system share sheet.
///
/// Android picks the apps from the intent's type, so the type has to match the
/// file itself: an m4a shared as video/mp4 offers the wrong targets, and a
/// mixed selection has to fall back to a common type instead of claiming to be
/// one file's kind. [mimeTypeFor] is the only place that mapping lives.
class FileShare {
  FileShare._();

  static const Map<String, String> _byExtension = {
    // video
    'mp4': 'video/mp4',
    'm4v': 'video/mp4',
    'mkv': 'video/x-matroska',
    'webm': 'video/webm',
    'mov': 'video/quicktime',
    'avi': 'video/x-msvideo',
    '3gp': 'video/3gpp',
    'ts': 'video/mp2t',
    // audio
    'm4a': 'audio/mp4',
    'mp3': 'audio/mpeg',
    'aac': 'audio/aac',
    'opus': 'audio/opus',
    'ogg': 'audio/ogg',
    'oga': 'audio/ogg',
    'wav': 'audio/wav',
    'flac': 'audio/flac',
    // photo
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'heic': 'image/heic',
  };

  /// The MIME type of one finished file, from its container and, when the
  /// container is not one we know, from the kind the model recorded.
  static String mimeTypeFor(DownloadTask task) {
    final known = _byExtension[task.container.trim().toLowerCase()];
    if (known != null) return known;
    return switch (fileKindOf(task)) {
      FileKind.photo => 'image/*',
      FileKind.audio => 'audio/*',
      FileKind.video => 'video/*',
    };
  }

  /// The type for a whole selection: the one type when they agree, the shared
  /// top level when they only agree on that (two kinds of video), and `*\/*`
  /// when they do not agree at all.
  static String mimeTypeForAll(List<DownloadTask> tasks) {
    if (tasks.isEmpty) return '*/*';
    final types = tasks.map(mimeTypeFor).toSet();
    if (types.length == 1) return types.first;
    final families = types.map((t) => t.split('/').first).toSet();
    if (families.length == 1) return '${families.first}/*';
    return '*/*';
  }

  /// Opens the system share sheet for [tasks]. Returns false when the sheet
  /// could not be opened at all, so the caller can say so instead of leaving
  /// the tap looking like it did nothing.
  static Future<bool> shareTasks(
    BuildContext context,
    List<DownloadTask> tasks,
  ) async {
    if (tasks.isEmpty) return true;
    // The share sheet only takes real files, so a MediaStore entry is copied
    // into the app's cache first.
    final saved = SavedFileService();
    // Kept together: a task whose file cannot be read is dropped, and the
    // remaining files must still be described by their own task's type.
    final shareable = <({DownloadTask task, String path})>[];
    for (final task in tasks) {
      final path = await saved.shareablePath(task);
      if (path == null) continue;
      shareable.add((task: task, path: path));
    }
    if (shareable.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.shareSheetFailed)),
        );
      }
      return false;
    }
    final files = [
      for (final item in shareable)
        XFile(item.path, mimeType: mimeTypeFor(item.task)),
    ];
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          subject: tasks.length == 1 ? tasks.first.mediaTitle : null,
        ),
      );
      return true;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.shareSheetFailed)),
        );
      }
      return false;
    }
  }
}
