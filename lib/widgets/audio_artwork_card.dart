import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import 'media_thumbnail.dart';

/// The artwork shown while an audio track plays.
///
/// It sizes itself to the height it is given: on a tall phone the circle is
/// 210dp, on a short one it shrinks so the title never overlaps the transport
/// controls below. The circle is what gives way, never the text.
class AudioArtworkCard extends StatelessWidget {
  const AudioArtworkCard({
    super.key,
    required this.thumbnailUrl,
    required this.isPlaying,
    required this.title,
  });

  final String thumbnailUrl;
  final bool isPlaying;
  final String title;

  static const double maxArtwork = 210;
  static const double minArtwork = 72;

  /// Room kept for the title and the gap above it.
  static const double _textAllowance = 64;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : maxArtwork + _textAllowance;
        final artwork = (available - _textAllowance)
            .clamp(minArtwork, maxArtwork)
            .toDouble();

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: artwork,
              height: artwork,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isPlaying ? AppTheme.accentGold : Colors.white24,
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryRed.withValues(alpha: 0.25),
                    blurRadius: 32,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: MediaThumbnail(
                thumbnailUrl: thumbnailUrl,
                isAudio: true,
                width: artwork,
                height: artwork,
                borderRadius: artwork / 2,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );
      },
    );
  }
}
