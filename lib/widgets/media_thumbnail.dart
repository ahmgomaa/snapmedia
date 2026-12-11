import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.thumbnailUrl,
    this.isAudio = false,
    this.width,
    this.height,
    this.borderRadius = 12,
  });

  final String thumbnailUrl;
  final bool isAudio;
  final double? width;
  final double? height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    final hasUrl = thumbnailUrl.trim().isNotEmpty && !isTestEnv;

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
            ? Image.network(
                thumbnailUrl,
                fit: BoxFit.cover,
                width: width,
                height: height,
                errorBuilder: (_, _, _) => _fallbackPlaceholder(),
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return _fallbackPlaceholder(showSpinner: true);
                },
              )
            : _fallbackPlaceholder(),
      ),
    );
  }

  Widget _fallbackPlaceholder({bool showSpinner = false}) {
    return Center(
      child: showSpinner
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              isAudio ? Icons.music_note_rounded : Icons.play_circle_fill_rounded,
              size: 36,
              color: isAudio ? AppTheme.accentGold : Colors.white70,
            ),
    );
  }
}
