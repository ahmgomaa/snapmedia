import 'media_item.dart';

/// One resolution the site offers, with the containers it came in.
///
/// A site reports the same height several times: once per container, and once
/// per stream. This collapses those into one row so the picker shows
/// resolutions, not raw formats.
///
/// A resolution that only exists as a separate video stream is a pair: the
/// row stands for that video joined with the best audio stream. The user sees
/// one row with the combined size and is never told there were two files.
class FormatChoice {
  FormatChoice({
    required this.height,
    required this.label,
    required this.muxed,
    required this.videoOnly,
    this.audioForPair,
  });

  final int height;
  final String label;

  /// Variants that already carry sound, best container first.
  final List<MediaFormatOption> muxed;

  /// Video-only variants at this height, best container first.
  final List<MediaFormatOption> videoOnly;

  /// The audio stream the extractor attached to this row's video, to be joined
  /// on so the row produces a file with sound. Null when it attached none.
  final MediaFormatOption? audioForPair;

  bool get hasSound => muxed.isNotEmpty;

  /// True when this row only exists by joining two streams.
  bool get isPair => muxed.isEmpty && videoOnly.isNotEmpty && audioForPair != null;

  /// True when the row can produce a file with sound, one way or the other.
  bool get playable => hasSound || isPair;

  /// Every stream this row could download, before joining.
  List<MediaFormatOption> get streams =>
      muxed.isNotEmpty ? muxed : videoOnly;

  /// Containers this height arrives in, MP4 first.
  List<String> get containers {
    final seen = <String>[];
    for (final option in streams) {
      if (!seen.contains(option.container)) seen.add(option.container);
    }
    return seen;
  }

  bool get hasContainers => containers.length > 1;

  /// The stream to download for [container], falling back to the best one.
  MediaFormatOption streamIn(String? container) {
    for (final option in streams) {
      if (option.container == container) return option;
    }
    return streams.first;
  }

  /// What the finished file will weigh: for a pair, both streams together.
  int sizeOf(MediaFormatOption stream) {
    final videoSize = stream.sizeBytes ?? 0;
    final audioSize = isPair ? (audioForPair?.sizeBytes ?? 0) : 0;
    return videoSize + audioSize;
  }

  /// True when any part of that total was worked out rather than stated.
  bool sizeIsApproximate(MediaFormatOption stream) {
    if (stream.sizeApproximate) return true;
    return isPair && (audioForPair?.sizeApproximate ?? false);
  }
}

/// Everything the picker needs to render one item, worked out once.
class FormatChoices {
  const FormatChoices({
    required this.video,
    required this.audio,
    required this.photos,
    required this.recommended,
  });

  /// Resolutions that will produce a file with sound, highest first.
  final List<FormatChoice> video;

  /// Audio-only options, biggest first.
  final List<MediaFormatOption> audio;

  /// Photo posts.
  final List<MediaFormatOption> photos;

  /// The row selected when the sheet opens, as a (choice, stream) pair.
  final FormatPick? recommended;

  bool get isEmpty => video.isEmpty && audio.isEmpty && photos.isEmpty;

  static const int _recommendedCeiling = 1080;


  /// MP4 first, because it plays everywhere.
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

  /// Containers the engine can join with an audio stream. MediaMuxer copies
  /// samples, so MP4 (H.264) is the only one that works.
  static bool _muxableContainer(String container) {
    final ext = container.toLowerCase();
    return ext == 'mp4' || ext == 'm4v';
  }

  static String _heightLabel(int height, String fallback) {
    if (height > 0) return '${height}p';
    return fallback.isEmpty ? 'Video' : fallback;
  }

  /// [canMux] is false until the download engine can join a video stream with
  /// an audio stream. While it is false a resolution that only exists as two
  /// streams is left out entirely, rather than offered as a silent file.
  factory FormatChoices.from(
    List<MediaFormatOption> formats, {
    bool canMux = false,
  }) {
    final byHeight = <int, FormatChoice>{};
    final audio = <MediaFormatOption>[];
    final photos = <MediaFormatOption>[];

    for (final option in formats) {
      if (option.isImage) {
        photos.add(option);
        continue;
      }
      if (option.isAudio) {
        // The engine fetches streams, it does not transcode: a "take the audio
        // out of this video" option would arrive as the video file with an
        // audio extension on it. A row that produces a wrong file is worse
        // than a row that is not there, so it is not offered.
        if (!option.requiresAudioExtraction) audio.add(option);
        continue;
      }
      // A page scan can find several unrelated clips with no height at all.
      // Keying them all to one row would hide every clip but the first, so
      // each unknown-height option gets a row of its own.
      final key = option.height > 0
          ? option.height
          : -(formats.indexOf(option) + 2);
      final choice = byHeight[key] ??
          FormatChoice(
            height: key,
            label: _heightLabel(key, option.qualityBadge ?? option.label),
            muxed: <MediaFormatOption>[],
            videoOnly: <MediaFormatOption>[],
          );
      if (option.hasAudio) {
        choice.muxed.add(option);
      } else {
        choice.videoOnly.add(option);
      }
      byHeight[key] = choice;
    }

    audio.sort((a, b) => (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0));

    final video = <FormatChoice>[];
    for (final choice in byHeight.values) {
      choice.muxed.sort((a, b) => _compareVariants(a, b));
      choice.videoOnly.sort((a, b) => _compareVariants(a, b));
      // The extractor attaches the audio stream to each video-only format it
      // can be muxed with, and leaves the ones it cannot empty. Picking an
      // audio stream here would propose Opus next to VP9 and be refused at
      // download time, so the picker only takes what it was handed.
      final pairedVideo = choice.muxed.isEmpty && choice.videoOnly.isNotEmpty
          ? choice.videoOnly.firstWhere(
              (option) => option.hasAudioPair,
              orElse: () => choice.videoOnly.first,
            )
          : null;
      MediaFormatOption? pair;
      if (pairedVideo != null && pairedVideo.hasAudioPair) {
        // The attached stream is usually also listed as an audio-only option,
        // so take that one: it carries the size, which is what makes the row's
        // combined size honest.
        pair = audio
                .where((option) => option.url == pairedVideo.audioUrl)
                .firstOrNull ??
            MediaFormatOption(
              id: '${pairedVideo.id}_audio',
              label: 'audio',
              container: pairedVideo.audioExtension.isEmpty
                  ? 'm4a'
                  : pairedVideo.audioExtension,
              isAudio: true,
              requiresAudioExtraction: false,
              url: pairedVideo.audioUrl,
            );
      }
      // MediaMuxer copies samples instead of re-encoding, so only H.264 in an
      // MP4 can be joined with AAC. A WebM stream at the same height cannot,
      // and offering it would queue nothing when the engine refuses it.
      var videoOnly = choice.videoOnly;
      var pairForRow = pair;
      if (pairForRow != null) {
        videoOnly = videoOnly
            .where((option) => _muxableContainer(option.container))
            .toList();
        if (videoOnly.isEmpty) pairForRow = null;
      }
      final resolved = FormatChoice(
        height: choice.height,
        label: choice.label,
        muxed: choice.muxed,
        videoOnly: videoOnly,
        audioForPair: pairForRow,
      );
      if (resolved.hasSound || (canMux && resolved.isPair)) {
        video.add(resolved);
      }
    }
    video.sort((a, b) => b.height.compareTo(a.height));

    return FormatChoices(
      video: video,
      audio: audio,
      photos: photos,
      recommended: _pickRecommended(video, audio, photos),
    );
  }

  static int _compareVariants(MediaFormatOption a, MediaFormatOption b) {
    final rank =
        _containerRank(a.container).compareTo(_containerRank(b.container));
    if (rank != 0) return rank;
    return (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0);
  }

  /// The best option at or below 1080p, else the smallest one on offer.
  static FormatPick? _pickRecommended(
    List<FormatChoice> video,
    List<MediaFormatOption> audio,
    List<MediaFormatOption> photos,
  ) {
    for (final choice in video) {
      if (choice.height <= 0 || choice.height <= _recommendedCeiling) {
        return FormatPick(choice, choice.streamIn(null));
      }
    }
    if (video.isNotEmpty) {
      return FormatPick(video.first, video.first.streamIn(null));
    }
    if (audio.isNotEmpty) return FormatPick(null, audio.first);
    if (photos.isNotEmpty) return FormatPick(null, photos.first);
    return null;
  }
}

/// A chosen row and the stream it will download.
class FormatPick {
  const FormatPick(this.choice, this.stream);

  /// Null for an audio-only or photo choice, which has no resolution row.
  final FormatChoice? choice;
  final MediaFormatOption stream;

  bool get isPair => choice?.isPair ?? false;

  int? get sizeBytes {
    final choice = this.choice;
    if (choice == null) return stream.sizeBytes;
    return choice.sizeOf(stream);
  }

  /// True when the shown size is an estimate rather than a stated one.
  bool get sizeApproximate {
    final choice = this.choice;
    if (choice == null) return stream.sizeApproximate;
    return choice.sizeIsApproximate(stream);
  }
}
