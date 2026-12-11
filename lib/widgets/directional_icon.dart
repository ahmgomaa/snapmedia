import 'package:material_ui/material_ui.dart';

/// Mirrors a horizontal icon in a right-to-left layout.
///
/// [Icon] already flips the icons that carry `matchTextDirection` (the back and
/// forward arrows, the chevrons). The media transport icons used by the player
/// (`skip_next`, `skip_previous`, `replay_10`, `forward_10`) do not carry it, so
/// they are mirrored here by hand. Only use this for those icons: wrapping a
/// mirroring icon would flip it back.
class DirectionalIcon extends StatelessWidget {
  const DirectionalIcon(this.icon, {super.key, this.size, this.color});

  final IconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final child = Icon(icon, size: size, color: color);
    if (Directionality.of(context) == TextDirection.ltr) {
      return child;
    }
    return Transform.flip(flipX: true, child: child);
  }
}
