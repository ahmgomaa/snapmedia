import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// One destination in [AppBottomBar].
class AppBottomBarItem {
  const AppBottomBarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
    this.badgeLabel,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Shown as a small count on the icon when above zero.
  final int badgeCount;

  /// Read out to screen readers instead of the bare number.
  final String? badgeLabel;
}

/// The app's bottom bar: a flat strip of icon-over-label destinations with a
/// red active state. Deliberately not a Material `NavigationBar` (its pill
/// indicator and 80dp height read as a generic Material app), and built so
/// every destination keeps a 48dp touch target and its label survives large
/// text and right-to-left layouts.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppBottomBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    // Grow the bar with the label instead of clipping it.
    final labelScale = textScaler.scale(11) / 11;
    final barHeight =
        AppTheme.bottomBarHeight + ((labelScale - 1).clamp(0.0, 1.5) * 18);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.cardColor,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barHeight,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _AppBottomBarDestination(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppBottomBarDestination extends StatelessWidget {
  const _AppBottomBarDestination({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppBottomBarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = theme.colorScheme.primary;
    final idleColor = theme.textTheme.bodySmall?.color ??
        theme.colorScheme.onSurfaceVariant;
    final color = selected ? activeColor : idleColor;

    final badge = item.badgeCount > 0
        ? Positioned(
            right: -8,
            top: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                // The 9px white count needs 4.5:1, which primaryRed (#FF3B30)
                // misses at 3.6:1; the deep red reaches 5.4:1.
                color: AppTheme.primaryRedDeep,
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          )
        : null;

    return Semantics(
      button: true,
      selected: selected,
      // excludeSemantics drops the InkWell's own tap action, so the label
      // alone would leave a screen reader unable to activate the tab.
      onTap: onTap,
      label: item.badgeCount > 0
          ? '${item.label}, ${item.badgeLabel ?? '${item.badgeCount} active'}'
          : item.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        splashColor: activeColor.withValues(alpha: 0.10),
        highlightColor: activeColor.withValues(alpha: 0.06),
        child: Stack(
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 26,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        selected ? item.selectedIcon : item.icon,
                        size: 23,
                        color: color,
                      ),
                      ?badge,
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      height: 1.15,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            // Active marker: a short red rule over the selected destination.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 2.5,
                  width: selected ? 26 : 0,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
