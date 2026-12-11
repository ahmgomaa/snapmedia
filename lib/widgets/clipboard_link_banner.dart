import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The small strip the shell shows when the clipboard holds a supported link.
///
/// One line of intent, one line of what it would paste, a Paste action and a
/// dismiss button, so it can be read and closed without hunting for either.
class ClipboardLinkBanner extends StatelessWidget {
  const ClipboardLinkBanner({
    super.key,
    required this.url,
    required this.onPaste,
    required this.onDismiss,
  });

  final String url;
  final VoidCallback onPaste;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.dividerColor)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.space12,
              AppTheme.space4,
              AppTheme.space4,
              AppTheme.space4,
            ),
            child: Row(
              children: [
                const Icon(Icons.content_paste_rounded, size: 18),
                const SizedBox(width: AppTheme.space8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Paste link?',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('clipboard_offer_paste'),
                  onPressed: onPaste,
                  child: const Text('Paste'),
                ),
                IconButton(
                  key: const Key('clipboard_offer_dismiss'),
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
