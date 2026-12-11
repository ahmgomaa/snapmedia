import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// A media still. Decoded at the size it is actually drawn at (layout size
/// times device pixel ratio) and kept on disk between launches, so a cold
/// start does not refetch every visible thumbnail and a 1280x720 still never
/// decodes at full size into a 68x44 slot.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.thumbnailUrl,
    this.isAudio = false,
    this.width,
    this.height,
    this.borderRadius = AppTheme.radiusSm,
    this.devicePixelRatio,
  });

  final String thumbnailUrl;
  final bool isAudio;
  final double? width;
  final double? height;
  final double borderRadius;

  /// Override for the pixel ratio used to size the decode. Callers that build
  /// a list can read it once and pass it down instead of letting every row ask
  /// for it.
  final double? devicePixelRatio;

  /// Layout width assumed when no width is given. Only the decode size uses it.
  static const double _fallbackWidth = 160;

  /// Longest edge we are willing to decode or store for a thumbnail.
  static const int _maxDecodeEdge = 1440;

  /// The decode width for a layout width times a pixel ratio.
  ///
  /// A caller-supplied ratio or width can be NaN or infinite, and `round()`
  /// throws on both, so the product is checked before it is rounded rather
  /// than only clamped afterwards.
  static int _decodeEdge(double layoutWidthTimesRatio) {
    if (!layoutWidthTimesRatio.isFinite || layoutWidthTimesRatio <= 0) {
      return _fallbackWidth.round();
    }
    return layoutWidthTimesRatio.round().clamp(1, _maxDecodeEdge);
  }

  @override
  Widget build(BuildContext context) {
    // Widget tests and goldens run without a network: draw the placeholder.
    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    final hasUrl = thumbnailUrl.trim().isNotEmpty && !isTestEnv;

    // View, not MediaQuery: depending on MediaQuery here makes every thumbnail
    // rebuild whenever any MediaQuery field changes, including the keyboard
    // opening. View only changes when the FlutterView itself does.
    final dpr = devicePixelRatio ?? View.of(context).devicePixelRatio;
    final layoutWidth = width ?? _fallbackWidth;
    // Only the width is pinned. Flutter's resize policy is exact, so asking
    // for both a width and a height would squeeze a 16:9 still into the slot's
    // shape; the height then follows the source aspect ratio and BoxFit.cover
    // crops instead of distorting.
    final decodeWidth = _decodeEdge(layoutWidth * dpr);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isAudio
                ? const [Color(0xFF3A1C1A), Color(0xFF7A281E)]
                : const [Color(0xFF1F2430), Color(0xFF2D3342)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: hasUrl
            ? CachedNetworkImage(
                imageUrl: thumbnailUrl,
                fit: BoxFit.cover,
                width: width,
                height: height,
                memCacheWidth: decodeWidth,
                maxWidthDiskCache: _maxDecodeEdge,
                maxHeightDiskCache: _maxDecodeEdge,
                fadeInDuration: const Duration(milliseconds: 120),
                placeholder: (_, _) => _fallbackPlaceholder(showSpinner: true),
                errorWidget: (_, _, _) => _fallbackPlaceholder(),
              )
            : _fallbackPlaceholder(),
      ),
    );
  }

  Widget _fallbackPlaceholder({bool showSpinner = false}) {
    return Center(
      child: showSpinner
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              isAudio ? Icons.music_note_rounded : Icons.play_circle_fill_rounded,
              size: 30,
              color: isAudio ? AppTheme.accentGold : Colors.white70,
            ),
    );
  }
}
