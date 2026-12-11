import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// The bar that appears while files are selected: what is selected, and what
/// can be done to the whole selection at once. Move joins it once the manager
/// can relocate a file and keep the task pointing at it.
class FileActionBar extends StatelessWidget {
  const FileActionBar({
    super.key,
    required this.selectedCount,
    required this.onShare,
    required this.onDelete,
  });

  final int selectedCount;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final none = selectedCount == 0;

    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5)),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(
            AppTheme.space16,
            AppTheme.space4,
            AppTheme.space4,
            AppTheme.space4,
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  l10n.selectedCount(selectedCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: none ? null : onShare,
                icon: const Icon(Icons.share_rounded, size: 20),
                label: Text(l10n.shareSelection),
              ),
              TextButton.icon(
                onPressed: none ? null : onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primaryRed,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                label: Text(l10n.deleteSelection),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
