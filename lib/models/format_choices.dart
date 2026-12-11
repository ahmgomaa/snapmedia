import 'media_item.dart';

/// One resolution the site offers, with the containers it came in.
///
/// A site reports the same height several times: once per container, and once
/// per stream that carries no audio. This collapses those into one row so the
/// picker shows resolutions, not raw formats.
class FormatChoice {
  FormatChoice({
    required this.height,
    required this.label,
    required this.withAudio,
    required this.silent,
  });

  final int height;
  final String label;

  /// Variants that carry sound, keyed by container in preference order.
  final List<MediaFormatOption> withAudio;

  /// Variants of the same height that carry no audio track.
  final List<MediaFormatOption> silent;

  bool get hasSound => withAudio.isNotEmpty;
  bool get hasSilent => silent.isNotEmpty;

  /// Every variant at this height, sound or not.
  List<MediaFormatOption> get all => [...withAudio, ...silent];

  /// Containers this height arrives in, MP4 first. A container may only exist
  /// as a silent stream, which is why this spans both lists.
  List<String> get containers {
    final seen = <String>[];
    for (final option in all) {
      if (!seen.contains(option.container)) seen.add(option.container);
    }
    return seen;
  }

  bool get hasContainers => containers.length > 1;

  /// The variant in [container] that carries sound, if there is one.
  MediaFormatOption? withSoundIn(String? container) {
    if (withAudio.isEmpty) return null;
    for (final option in withAudio) {
      if (option.container == container) return option;
    }
    return withAudio.first;
  }

  /// The silent variant in [container], if there is one.
  MediaFormatOption? silentIn(String? container) {
    if (silent.isEmpty) return null;
    for (final option in silent) {
      if (option.container == container) return option;
    }
    return silent.first;
  }

  /// The variant to download when the row is selected with [container] and the
  /// silent variant is not asked for.
  MediaFormatOption get preferred =>
      withAudio.isNotEmpty ? withAudio.first : silent.first;
}

/// Everything the picker needs to render one item, worked out once.
class FormatChoices {
  const FormatChoices({
    required this.video,
    required this.audio,
    required this.photos,
    required this.recommended,
  });

  /// Muxed video resolutions, highest first.
  final List<FormatChoice> video;

  /// Audio-only options, best bitrate first.
  final List<MediaFormatOption> audio;

  /// Photo posts.
  final List<MediaFormatOption> photos;

  /// The option to download if the user touches nothing.
  final MediaFormatOption? recommended;

  bool get isEmpty => video.isEmpty && audio.isEmpty && photos.isEmpty;

  static const int _recommendedCeiling = 1080;

  /// Container preference: MP4 first, because it plays everywhere.
  static int _containerRank(String container) {
    switch (container.toLowerCase()) {
      case 'mp4':
        return 0;
      case 'webm':
        return 1;
      default:
        return 2;
    }
  }

  static String _heightLabel(int height, String fallback) {
    if (height > 0) return '${height}p';
    return fallback.isEmpty ? 'Video' : fallback;
  }

  factory FormatChoices.from(List<MediaFormatOption> formats) {
    final videoByHeight = <int, FormatChoice>{};
    final audio = <MediaFormatOption>[];
    final photos = <MediaFormatOption>[];

    for (final option in formats) {
      if (option.isImage) {
        photos.add(option);
        continue;
      }
      if (option.isAudio) {
        audio.add(option);
        continue;
      }
      final key = option.height > 0 ? option.height : -1;
      final existing = videoByHeight[key];
      final choice =
          existing ??
          FormatChoice(
            height: key,
            label: _heightLabel(key, option.qualityBadge ?? option.label),
            withAudio: <MediaFormatOption>[],
            silent: <MediaFormatOption>[],
          );
      if (option.hasAudio) {
        choice.withAudio.add(option);
      } else {
        choice.silent.add(option);
      }
      videoByHeight[key] = choice;
    }

    final video = videoByHeight.values.toList()
      ..sort((a, b) => b.height.compareTo(a.height));
    for (final choice in video) {
      choice.withAudio.sort((a, b) {
        final rank = _containerRank(a.container)
            .compareTo(_containerRank(b.container));
        if (rank != 0) return rank;
        return (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0);
      });
      choice.silent.sort(
        (a, b) => (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0),
      );
    }
    audio.sort((a, b) => (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0));

    return FormatChoices(
      video: video,
      audio: audio,
      photos: photos,
      recommended: _pickRecommended(video, audio, photos),
    );
  }

  /// The best muxed option at or below 1080p, else the smallest muxed one,
  /// else the best audio, else the first photo.
  static MediaFormatOption? _pickRecommended(
    List<FormatChoice> video,
    List<MediaFormatOption> audio,
    List<MediaFormatOption> photos,
  ) {
    MediaFormatOption? best;
    for (final choice in video) {
      if (!choice.hasSound) continue;
      final option = choice.withAudio.first;
      if (option.height <= 0 || option.height <= _recommendedCeiling) {
        best = option;
        break;
      }
    }
    if (best != null) return best;
    for (final choice in video) {
      if (choice.hasSound) return choice.withAudio.first;
    }
    if (audio.isNotEmpty) return audio.first;
    if (photos.isNotEmpty) return photos.first;
    return null;
  }
}
