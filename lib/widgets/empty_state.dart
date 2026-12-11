import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// What a screen shows when it has nothing yet: an icon, a plain statement of
/// the situation, and the next thing the person can do. Never a dead end.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  /// Laid out as a card that sits inline in a list instead of filling a screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actions = <Widget>[
      if (actionLabel != null && onAction != null)
        FilledButton(onPressed: onAction, child: Text(actionLabel!)),
      if (secondaryActionLabel != null && onSecondaryAction != null)
        TextButton(
          onPressed: onSecondaryAction,
          child: Text(secondaryActionLabel!),
        ),
    ];

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.space16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _iconBadge(theme, size: 40, iconSize: 20),
                const SizedBox(width: AppTheme.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(message, style: theme.textTheme.bodySmall),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: AppTheme.space12),
                        Wrap(
                          spacing: AppTheme.space8,
                          runSpacing: AppTheme.space8,
                          children: actions,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _iconBadge(theme, size: 64, iconSize: 30),
            const SizedBox(height: AppTheme.space16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppTheme.space8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppTheme.space20),
              Wrap(
                spacing: AppTheme.space8,
                runSpacing: AppTheme.space8,
                alignment: WrapAlignment.center,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _iconBadge(ThemeData theme, {required double size, required double iconSize}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size / 2.8),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Icon(icon, size: iconSize, color: theme.colorScheme.primary),
    );
  }
}
