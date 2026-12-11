import '../models/media_item.dart';
import '../models/site_bookmark.dart';

class CuratedCatalog {
  CuratedCatalog._();

  static const List<String> categories = [
    'For You',
    'Trending',
    'Music',
    'Short Clips',
    'Animation',
    'Nature & HD',
    'Science & Space',
  ];

  static const List<SiteBookmark> builtInBookmarks = [
    SiteBookmark(
      id: 'builtin_ia_movies',
      title: 'Archive Video',
      url: 'https://archive.org/details/movies',
      iconName: 'movie',
      colorHex: 0xFFFF3B30,
      isBuiltIn: true,
    ),
    SiteBookmark(
      id: 'builtin_ia_audio',
      title: 'Archive Audio',
      url: 'https://archive.org/details/audio',
      iconName: 'music_note',
      colorHex: 0xFFFF9500,
      isBuiltIn: true,
    ),
    SiteBookmark(
      id: 'builtin_wikimedia',
      title: 'Wikimedia',
      url: 'https://commons.wikimedia.org/wiki/Category:Videos',
      iconName: 'video_library',
      colorHex: 0xFF2563EB,
      isBuiltIn: true,
    ),
    SiteBookmark(
      id: 'builtin_nasa',
      title: 'NASA Media',
      url: 'https://www.nasa.gov/multimedia/',
      iconName: 'rocket_launch',
      colorHex: 0xFF0EA5E9,
      isBuiltIn: true,
    ),
    SiteBookmark(
      id: 'builtin_blender',
      title: 'Blender Films',
      url: 'https://studio.blender.org/films/',
      iconName: 'animation',
      colorHex: 0xFFF97316,
      isBuiltIn: true,
    ),
    SiteBookmark(
      id: 'builtin_pd_films',
      title: 'Classic Films',
      url: 'https://archive.org/details/feature_films',
      iconName: 'theaters',
      colorHex: 0xFF10B981,
      isBuiltIn: true,
    ),
  ];

  static const List<MediaItem> items = [
    MediaItem(
      id: 'BigBuckBunny_124',
      title: 'Big Buck Bunny (Blender Open Movie)',
      author: 'Blender Foundation',
      thumbnailUrl: 'https://archive.org/services/img/BigBuckBunny_124',
      durationSeconds: 596,
      category: 'Animation',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/BigBuckBunny_124',
      previewStreamUrl:
          'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4',
      viewCount: 4820000,
      formats: [
        MediaFormatOption(
          id: 'bbb_extract_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url:
              'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4',
          sizeBytes: 8663000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'bbb_mp4_hd',
          label: '720p Surround MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4',
          sizeBytes: 61878609,
          qualityBadge: 'HD',
        ),
        MediaFormatOption(
          id: 'bbb_mp4_fast',
          label: '240p Fast MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/BigBuckBunny_328/BigBuckBunny_512kb.mp4',
          sizeBytes: 43315070,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'CosmosLaundromatFirstCycle',
      title: 'Cosmos Laundromat: First Cycle (1080p)',
      author: 'Blender Institute',
      thumbnailUrl:
          'https://archive.org/services/img/CosmosLaundromatFirstCycle',
      durationSeconds: 731,
      category: 'Trending',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/CosmosLaundromatFirstCycle',
      previewStreamUrl:
          'https://archive.org/download/CosmosLaundromatFirstCycle/Cosmos%20Laundromat%20-%20First%20Cycle%20%281080p%29.mp4',
      viewCount: 2350000,
      formats: [
        MediaFormatOption(
          id: 'cl_extract_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url:
              'https://archive.org/download/CosmosLaundromatFirstCycle/Cosmos%20Laundromat%20-%20First%20Cycle%20%281080p%29.mp4',
          sizeBytes: 24500000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'cl_1080p',
          label: '1080p Full HD MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/CosmosLaundromatFirstCycle/Cosmos%20Laundromat%20-%20First%20Cycle%20%281080p%29.mp4',
          sizeBytes: 220087570,
          qualityBadge: 'HD',
        ),
      ],
    ),
    MediaItem(
      id: 'FREE_background_music_dhalius',
      title: 'Blood City — Energetic Synth & Beat (CC)',
      author: 'Dhalius Music',
      thumbnailUrl:
          'https://archive.org/services/img/FREE_background_music_dhalius',
      durationSeconds: 130,
      category: 'Music',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/FREE_background_music_dhalius',
      previewStreamUrl:
          'https://archive.org/download/FREE_background_music_dhalius/BloodCity.mp3',
      viewCount: 940000,
      formats: [
        MediaFormatOption(
          id: 'dhalius_mp3',
          label: 'MP3 High Quality',
          container: 'mp3',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/FREE_background_music_dhalius/BloodCity.mp3',
          sizeBytes: 5207137,
          qualityBadge: 'MP3',
        ),
        MediaFormatOption(
          id: 'dhalius_ogg',
          label: 'OGG Vorbis Compact',
          container: 'ogg',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/FREE_background_music_dhalius/BloodCity.ogg',
          sizeBytes: 1524261,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'FREE_background_music_dhalius_2',
      title: 'Ambient Chill Acoustic Loop (Royalty Free)',
      author: 'Dhalius Music',
      thumbnailUrl:
          'https://archive.org/services/img/FREE_background_music_dhalius',
      durationSeconds: 58,
      category: 'Music',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/FREE_background_music_dhalius',
      previewStreamUrl:
          'https://archive.org/download/FREE_background_music_dhalius/BackgroundMusica2.mp3',
      viewCount: 620000,
      formats: [
        MediaFormatOption(
          id: 'dhalius2_mp3',
          label: 'MP3 192K',
          container: 'mp3',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/FREE_background_music_dhalius/BackgroundMusica2.mp3',
          sizeBytes: 1388426,
          qualityBadge: 'MP3',
        ),
        MediaFormatOption(
          id: 'dhalius2_ogg',
          label: 'OGG Vorbis',
          container: 'ogg',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/FREE_background_music_dhalius/BackgroundMusica2.ogg',
          sizeBytes: 600576,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'ElephantsDream',
      title: 'Elephants Dream — Soundtrack & Audio Mix',
      author: 'Orange Open Movie Project',
      thumbnailUrl: 'https://archive.org/services/img/ElephantsDream',
      durationSeconds: 658,
      category: 'Music',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/ElephantsDream',
      previewStreamUrl:
          'https://archive.org/download/ElephantsDream/ED-CM-5.1-DVD-C.mp3',
      viewCount: 1410000,
      formats: [
        MediaFormatOption(
          id: 'ed_mp3_hq',
          label: 'MP3 VBR Surround Mix',
          container: 'mp3',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/ElephantsDream/ED-CM-5.1-DVD-C.mp3',
          sizeBytes: 8280576,
          qualityBadge: 'HQ',
        ),
        MediaFormatOption(
          id: 'ed_mp3_64k',
          label: 'MP3 64K Compact',
          container: 'mp3',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/ElephantsDream/ED-CM-5.1-DVD-C_64kb.mp3',
          sizeBytes: 5265158,
          qualityBadge: 'FAST',
        ),
        MediaFormatOption(
          id: 'ed_ogg',
          label: 'OGG Vorbis',
          container: 'ogg',
          isAudio: true,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/ElephantsDream/ED-CM-5.1-DVD-C.ogg',
          sizeBytes: 4635596,
          qualityBadge: 'OGG',
        ),
      ],
    ),
    MediaItem(
      id: 'MSFC-0601215',
      title: 'Laminar Flow in Liquid Onboard the ISS',
      author: 'NASA Marshall Space Flight Center',
      thumbnailUrl: 'https://archive.org/services/img/MSFC-0601215',
      durationSeconds: 187,
      category: 'Science & Space',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/MSFC-0601215',
      previewStreamUrl:
          'https://archive.org/download/MSFC-0601215/0601215.mp4',
      viewCount: 1180000,
      formats: [
        MediaFormatOption(
          id: 'iss_extract_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: 'https://archive.org/download/MSFC-0601215/0601215.mp4',
          sizeBytes: 2400000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'iss_mp4_hq',
          label: 'MP4 Standard (288p)',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://archive.org/download/MSFC-0601215/0601215.mp4',
          sizeBytes: 18346064,
          qualityBadge: 'MP4',
        ),
        MediaFormatOption(
          id: 'iss_mp4_fast',
          label: 'MP4 Fast 512kb',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://archive.org/download/MSFC-0601215/0601215_512kb.mp4',
          sizeBytes: 7574781,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'NasaSciFiles-TheScientificMethod',
      title: 'NASA SCI Files: The Scientific Method',
      author: 'NASA LaRC Office of Education',
      thumbnailUrl:
          'https://archive.org/services/img/NasaSciFiles-TheScientificMethod',
      durationSeconds: 204,
      category: 'Science & Space',
      sourceName: 'Archive.org',
      pageUrl:
          'https://archive.org/details/NasaSciFiles-TheScientificMethod',
      previewStreamUrl:
          'https://archive.org/download/NasaSciFiles-TheScientificMethod/NASAWF-TheScientificMethod.mp4',
      viewCount: 840000,
      formats: [
        MediaFormatOption(
          id: 'nasa_sci_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url:
              'https://archive.org/download/NasaSciFiles-TheScientificMethod/NASAWF-TheScientificMethod.mp4',
          sizeBytes: 2800000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'nasa_sci_480',
          label: '480p MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/NasaSciFiles-TheScientificMethod/NASAWF-TheScientificMethod.mp4',
          sizeBytes: 20087978,
          qualityBadge: 'SD',
        ),
        MediaFormatOption(
          id: 'nasa_sci_240',
          label: '240p Fast MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://archive.org/download/NasaSciFiles-TheScientificMethod/NASAWF-TheScientificMethod_512kb.mp4',
          sizeBytes: 14834305,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'wm_ocean_bloom',
      title: 'NASA SVS: An Ocean in Bloom (4K WebM)',
      author: 'NASA / Wikimedia Commons',
      thumbnailUrl:
          'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8b/An_Ocean_in_Bloom_%28SVS14648_-_NHQ_2024_0724_AnOceanInBloom_PROMO3%29.webm/500px-An_Ocean_in_Bloom_%28SVS14648_-_NHQ_2024_0724_AnOceanInBloom_PROMO3%29.webm.jpg',
      durationSeconds: 45,
      category: 'Nature & HD',
      sourceName: 'Wikimedia',
      pageUrl:
          'https://commons.wikimedia.org/wiki/File:An_Ocean_in_Bloom_(SVS14648_-_NHQ_2024_0724_AnOceanInBloom_PROMO3).webm',
      previewStreamUrl:
          'https://upload.wikimedia.org/wikipedia/commons/8/8b/An_Ocean_in_Bloom_%28SVS14648_-_NHQ_2024_0724_AnOceanInBloom_PROMO3%29.webm',
      viewCount: 510000,
      formats: [
        MediaFormatOption(
          id: 'wm_ocean_webm',
          label: 'HD Original WebM',
          container: 'webm',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://upload.wikimedia.org/wikipedia/commons/8/8b/An_Ocean_in_Bloom_%28SVS14648_-_NHQ_2024_0724_AnOceanInBloom_PROMO3%29.webm',
          sizeBytes: 250160617,
          qualityBadge: 'HD',
        ),
      ],
    ),
    MediaItem(
      id: 'wm_mt_hood',
      title: 'Mt. Hood Aerial Mountain Flyover',
      author: 'Wikimedia Commons',
      thumbnailUrl:
          'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/99/Mt_Hood_Aerial_View.webm/500px-Mt_Hood_Aerial_View.webm.jpg',
      durationSeconds: 28,
      category: 'Short Clips',
      sourceName: 'Wikimedia',
      pageUrl:
          'https://commons.wikimedia.org/wiki/File:Mt_Hood_Aerial_View.webm',
      previewStreamUrl:
          'https://upload.wikimedia.org/wikipedia/commons/9/99/Mt_Hood_Aerial_View.webm',
      viewCount: 390000,
      formats: [
        MediaFormatOption(
          id: 'wm_mthood_webm',
          label: 'Original WebM Clip',
          container: 'webm',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://upload.wikimedia.org/wikipedia/commons/9/99/Mt_Hood_Aerial_View.webm',
          sizeBytes: 4020061,
          qualityBadge: 'FAST',
        ),
      ],
    ),
    MediaItem(
      id: 'wm_forest_mist',
      title: 'Misty Forest Canopy & Mountain Rain',
      author: 'Wikimedia Commons',
      thumbnailUrl:
          'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/ff/From_the_mountain_high%2C_the_forest_stretches_like_a_green_ocean%2C_kissed_by_mist_and_rain_%E2%80%94_a_silent_breath_of_nature%2C_and_continue_with_move_on.webm/500px-From_the_mountain_high%2C_the_forest_stretches_like_a_green_ocean%2C_kissed_by_mist_and_rain_%E2%80%94_a_silent_breath_of_nature%2C_and_continue_with_move_on.webm.jpg',
      durationSeconds: 32,
      category: 'Nature & HD',
      sourceName: 'Wikimedia',
      pageUrl:
          'https://commons.wikimedia.org/wiki/Category:Videos',
      previewStreamUrl:
          'https://upload.wikimedia.org/wikipedia/commons/f/ff/From_the_mountain_high%2C_the_forest_stretches_like_a_green_ocean%2C_kissed_by_mist_and_rain_%E2%80%94_a_silent_breath_of_nature%2C_and_continue_with_move_on.webm',
      viewCount: 270000,
      formats: [
        MediaFormatOption(
          id: 'wm_forest_webm',
          label: 'HD Nature WebM',
          container: 'webm',
          isAudio: false,
          requiresAudioExtraction: false,
          url:
              'https://upload.wikimedia.org/wikipedia/commons/f/ff/From_the_mountain_high%2C_the_forest_stretches_like_a_green_ocean%2C_kissed_by_mist_and_rain_%E2%80%94_a_silent_breath_of_nature%2C_and_continue_with_move_on.webm',
          sizeBytes: 25467133,
          qualityBadge: 'HD',
        ),
      ],
    ),
    MediaItem(
      id: 'AboutBan1935',
      title: 'About Bananas — Vintage Documentary (1935)',
      author: 'Castle Films',
      thumbnailUrl: 'https://archive.org/services/img/AboutBan1935',
      durationSeconds: 664,
      category: 'Trending',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/AboutBan1935',
      previewStreamUrl:
          'https://archive.org/download/AboutBan1935/AboutBan1935.mp4',
      viewCount: 1920000,
      formats: [
        MediaFormatOption(
          id: 'ban_mp3',
          label: 'MP3 Audio Track',
          container: 'mp3',
          isAudio: true,
          requiresAudioExtraction: false,
          url: 'https://archive.org/download/AboutBan1935/AboutBan1935.mp3',
          sizeBytes: 5308416,
          qualityBadge: 'MP3',
        ),
        MediaFormatOption(
          id: 'ban_m4a',
          label: 'Extract Audio (M4A)',
          container: 'm4a',
          isAudio: true,
          requiresAudioExtraction: true,
          url: 'https://archive.org/download/AboutBan1935/AboutBan1935.mp4',
          sizeBytes: 8500000,
          qualityBadge: 'M4A',
        ),
        MediaFormatOption(
          id: 'ban_mp4',
          label: '480p Classic MP4',
          container: 'mp4',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://archive.org/download/AboutBan1935/AboutBan1935.mp4',
          sizeBytes: 68512128,
          qualityBadge: 'SD',
        ),
      ],
    ),
    MediaItem(
      id: 'Sintel',
      title: 'Sintel (Blender Open Fantasy Short)',
      author: 'Blender Foundation',
      thumbnailUrl: 'https://archive.org/services/img/Sintel',
      durationSeconds: 888,
      category: 'Animation',
      sourceName: 'Archive.org',
      pageUrl: 'https://archive.org/details/Sintel',
      previewStreamUrl:
          'https://archive.org/download/Sintel/sintel-2048-stereo.ogv',
      viewCount: 3120000,
      formats: [
        MediaFormatOption(
          id: 'sintel_ogv',
          label: 'Stereo Ogg Video',
          container: 'ogv',
          isAudio: false,
          requiresAudioExtraction: false,
          url: 'https://archive.org/download/Sintel/sintel-2048-stereo.ogv',
          sizeBytes: 69900656,
          qualityBadge: 'OPEN',
        ),
      ],
    ),
  ];

  static List<MediaItem> filterByCategory(String category) {
    if (category == 'For You') {
      return items;
    }
    return items.where((item) => item.category == category).toList();
  }

  static List<MediaItem> search(String query) {
    final lower = query.trim().toLowerCase();
    if (lower.isEmpty) return items;
    return items.where((item) {
      return item.title.toLowerCase().contains(lower) ||
          item.author.toLowerCase().contains(lower) ||
          item.category.toLowerCase().contains(lower);
    }).toList();
  }
}
