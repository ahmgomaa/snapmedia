// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SnapMedia';

  @override
  String get navHome => 'Home';

  @override
  String get navLink => 'Link';

  @override
  String get navBrowser => 'Browser';

  @override
  String get navMyFiles => 'My Files';

  @override
  String get navMe => 'Me';

  @override
  String get addedToDownloadQueue => 'Added to download queue';

  @override
  String get view => 'View';

  @override
  String get cancel => 'Cancel';

  @override
  String get retry => 'Retry';

  @override
  String get clear => 'Clear';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get resume => 'Resume';

  @override
  String get next => 'Next';

  @override
  String get previous => 'Previous';

  @override
  String get download => 'Download';

  @override
  String get closePlayer => 'Close player';

  @override
  String get loop => 'Loop';

  @override
  String get rewind10s => 'Rewind 10s';

  @override
  String get forward10s => 'Forward 10s';

  @override
  String get toggleRotation => 'Toggle rotation';

  @override
  String get minimizeToMiniPlayer => 'Minimize to Mini-Player';

  @override
  String get noMediaSelected => 'No media selected';

  @override
  String get downloadFailed => 'Download failed';

  @override
  String get unknownSize => 'Unknown size';

  @override
  String get siteFallback => 'Site';

  @override
  String get webFallback => 'Web';

  @override
  String get snapmediaDownload => 'SnapMedia download';

  @override
  String get thatLink => 'That link';

  @override
  String megabytesPerSecond(String value) {
    return '$value MB/s';
  }

  @override
  String kilobytesPerSecond(String value) {
    return '$value KB/s';
  }

  @override
  String get switchToLightMode => 'Switch to light mode';

  @override
  String get switchToNightMode => 'Switch to night mode';

  @override
  String get myFilesTitle => 'My Files';

  @override
  String downloadingTab(int count) {
    return 'Downloading ($count)';
  }

  @override
  String downloadedTab(int count) {
    return 'Downloaded ($count)';
  }

  @override
  String get noActiveDownloads => 'No active downloads';

  @override
  String get noActiveDownloadsBody =>
      'Pick any video or track from Home or Browser to start downloading.';

  @override
  String itemsInQueue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items in queue',
      one: '1 item in queue',
    );
    return '$_temp0';
  }

  @override
  String get pauseAll => 'Pause All';

  @override
  String get resumeAll => 'Resume All';

  @override
  String get filterAll => 'All';

  @override
  String get filterVideo => 'Video';

  @override
  String get noOfflineFiles => 'No offline files in this view yet.';

  @override
  String get deleteFile => 'Delete file';

  @override
  String get statusQueued => 'Queued';

  @override
  String get statusWaitingForWifi => 'Waiting for Wi-Fi';

  @override
  String get statusPaused => 'Paused';

  @override
  String get statusExtractingAudio => 'Extracting Audio...';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusCanceled => 'Canceled';

  @override
  String fileMeta(String container, String size) {
    return '$container • $size';
  }

  @override
  String get settingsTitle => 'Me & Settings';

  @override
  String get unlimited => 'Unlimited';

  @override
  String get maxSpeedTitle => 'Max Download Speed';

  @override
  String get maxConcurrentTitle => 'Max Concurrent Downloads';

  @override
  String simultaneousDownloads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count simultaneous downloads',
      one: '1 simultaneous download',
    );
    return '$_temp0';
  }

  @override
  String get offlineMediaStorage => 'Offline Media Storage';

  @override
  String get refreshStorageTotal => 'Refresh storage total';

  @override
  String storageSummary(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0 · $size';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get nightMode => 'Night Mode';

  @override
  String get darkThemeActive => 'Dark obsidian theme active';

  @override
  String get lightThemeActive => 'Standard light theme active';

  @override
  String get downloadManager => 'Download Manager';

  @override
  String get wifiOnlyDownloads => 'Wi-Fi Only Downloads';

  @override
  String get wifiOnlySubtitle => 'Hold new downloads until Wi-Fi is available';

  @override
  String get maxSpeedLimit => 'Max Speed Limit';

  @override
  String get concurrentDownloads => 'Concurrent Downloads';

  @override
  String parallelTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parallel tasks',
      one: '1 parallel task',
    );
    return '$_temp0';
  }

  @override
  String get aboutSection => 'About';

  @override
  String aboutVersion(String version) {
    return 'SnapMedia v$version (Open Media Edition)';
  }

  @override
  String get aboutBody =>
      'Built for offline playback of media you are allowed to download: direct non-DRM HTML5 audio and video streams from any page you open in the browser.';

  @override
  String get linkTitle => 'Download from a link';

  @override
  String get linkIntro =>
      'Paste a link from YouTube, X, TikTok or Facebook. SnapMedia reads the formats the site itself reports, then downloads the one you pick. Some YouTube videos ask you to sign in before they will hand over their streams, and SnapMedia says so instead of downloading.';

  @override
  String get pasteLinkFirst => 'Paste a link first.';

  @override
  String get couldNotReadLink => 'Could not read that link.';

  @override
  String couldNotStartDownload(String error) {
    return 'Could not start that download: $error';
  }

  @override
  String downloadingFormat(String format) {
    return 'Downloading $format';
  }

  @override
  String get openMediaBrowser => 'Open Media Browser';

  @override
  String readingFormats(String site) {
    return 'Reading $site formats with the extractor';
  }

  @override
  String extractorFailed(String site, String error) {
    return '$site needs the extractor, which failed: $error';
  }

  @override
  String noFormatsFrom(String site) {
    return '$site returned no downloadable formats.';
  }

  @override
  String detectedAudio(String container) {
    return 'Detected $container Audio';
  }

  @override
  String detectedVideo(String container) {
    return 'Detected $container Video';
  }

  @override
  String get extractAudioM4a => 'Extract Audio (M4A)';

  @override
  String get noDetectedMedia =>
      'No downloadable HTML5 video/audio detected yet. Start playing a video on the page or tap Scan.';

  @override
  String downloadCount(int count) {
    return 'Download ($count)';
  }

  @override
  String get scanMedia => 'Scan Media';

  @override
  String readingSite(String site) {
    return 'Reading $site';
  }

  @override
  String get backTooltip => 'Back';

  @override
  String get forwardTooltip => 'Forward';

  @override
  String get scanPageTooltip => 'Scan page for media';

  @override
  String get reloadTooltip => 'Reload';

  @override
  String get urlHint => 'Enter a URL or search the web';

  @override
  String get fetchingFormats => 'Fetching available formats...';

  @override
  String get noStreamsFound =>
      'No downloadable video, audio or photo file was found for this item.';

  @override
  String get musicAndAudio => 'Music & Audio';

  @override
  String get videoResolution => 'Video Resolution';

  @override
  String get selectFormat => 'Select a format';

  @override
  String downloadFormat(String label, String size) {
    return 'Download $label ($size)';
  }

  @override
  String downloadFormatNoSize(String label) {
    return 'Download $label';
  }

  @override
  String get pasteHttpLink =>
      'Paste a link that starts with http:// or https://';

  @override
  String get urlFieldHint => 'Paste a video or audio link';

  @override
  String get close => 'Close';

  @override
  String get linkDidNotResolve => 'That link did not resolve';

  @override
  String get openInAppBrowser => 'Open in the in-app browser';

  @override
  String get pasteNothing =>
      'Nothing to paste. Copy a video or audio link first.';

  @override
  String get pasteNotLink =>
      'That is not a link. Copy a URL that starts with http:// or https://.';

  @override
  String get pasteFromClipboard => 'Paste a link from the clipboard';

  @override
  String get getThisFile => 'Get this file';

  @override
  String get getFile => 'Get file';

  @override
  String get directLinkDetected => 'Direct link detected';

  @override
  String get nothingDownloadingYet => 'Nothing downloading yet';

  @override
  String get nothingDownloadingBody =>
      'Paste a link above, or open any page in the in-app browser and download what it finds. Saved files appear here and in My Files.';

  @override
  String get pasteLink => 'Paste a link';

  @override
  String get seeAll => 'See all';

  @override
  String get recentlySaved => 'Recently saved';

  @override
  String get sitesSnapmediaReads => 'Sites SnapMedia can read';

  @override
  String get sitesSubtitle =>
      'The Link tab asks these sites for their real formats instead of looking for a plain video file.';

  @override
  String get filterPhotos => 'Photos';

  @override
  String get photos => 'Photos';

  @override
  String get cancelDownload => 'Cancel download';

  @override
  String get tryAgain => 'Try again';

  @override
  String foundOnPage(int count) {
    return '$count found on the page';
  }

  @override
  String downloadingCount(int count) {
    return '$count downloading';
  }

  @override
  String downloadsCount(int count) {
    return 'Downloads ($count)';
  }

  @override
  String get videoSection => 'Video';

  @override
  String get audioOnly => 'Audio only';

  @override
  String get recommended => 'Recommended';

  @override
  String get chooseQuality => 'Choose quality';

  @override
  String get homeTitle => 'Download';

  @override
  String get homeSubtitle => 'Paste, pick a quality, done';

  @override
  String get paste => 'Paste';

  @override
  String get withSound => 'with sound';

  @override
  String get qualityUltraHd => '4K';

  @override
  String get qualityFullHd => 'Full HD';

  @override
  String get qualityHd => 'HD';

  @override
  String get qualitySd => 'SD';

  @override
  String get statusWaitingInQueue => 'Waiting in queue';

  @override
  String get statusConvertingAudio => 'Converting to audio';

  @override
  String savedWithSize(String size) {
    return 'Saved  •  $size';
  }

  @override
  String get etaUnderSecond => 'under a second left';

  @override
  String etaSeconds(String value) {
    return '${value}s left';
  }

  @override
  String etaMinutes(String value) {
    return '$value min left';
  }

  @override
  String etaHours(String value) {
    return '$value h left';
  }

  @override
  String get failureUnknownLink =>
      'SnapMedia does not recognise that link. Paste a link to a page with a video on it, or a direct link to a media file.';

  @override
  String get failureExtractorFailed =>
      'The extractor could not read that link. Try again, or open the page in the browser tab.';

  @override
  String get failureLinkExpired =>
      'That link no longer works. Get a fresh link from the site.';

  @override
  String get failureNetwork =>
      'No connection right now. Check your network and try again.';

  @override
  String get failureNoSpace =>
      'There is not enough space on the device. Free some space and try again.';

  @override
  String get failurePermission =>
      'SnapMedia is not allowed to write to storage. Allow it in the device settings and try again.';

  @override
  String get failureUnknown => 'That download failed. Try again.';

  @override
  String get sortFilesTitle => 'Sort files';

  @override
  String sortByField(String field) {
    return 'Sort by $field';
  }

  @override
  String get sortByDate => 'Date added';

  @override
  String get sortBySize => 'File size';

  @override
  String get sortByName => 'Name';

  @override
  String get sortByType => 'Type';

  @override
  String get sortDateDetail => 'Newest first';

  @override
  String get sortSizeDetail => 'Largest first';

  @override
  String get sortNameDetail => 'A to Z';

  @override
  String get sortTypeDetail => 'Videos, then audio, then photos';

  @override
  String get searchDownloads => 'Search downloaded files';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get selectEveryFile => 'Select every file in view';

  @override
  String get stopSelecting => 'Stop selecting';

  @override
  String selectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '1 selected',
    );
    return '$_temp0';
  }

  @override
  String get shareSelection => 'Share';

  @override
  String get deleteSelection => 'Delete';

  @override
  String get undoDelete => 'Undo';

  @override
  String deletedFile(String title) {
    return 'Deleted \"$title\"';
  }

  @override
  String deletedFiles(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted $count files',
      one: 'Deleted 1 file',
    );
    return '$_temp0';
  }

  @override
  String filesSummary(num count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files • $size',
      one: '1 file • $size',
    );
    return '$_temp0';
  }

  @override
  String get fileKindVideo => 'Video';

  @override
  String get fileKindAudio => 'Audio';

  @override
  String get fileKindPhoto => 'Photo';

  @override
  String fileActions(String title) {
    return 'Actions for $title';
  }

  @override
  String fileDate(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String get noFilesYet => 'No files yet';

  @override
  String get noFilesYetBody =>
      'Finished downloads land here with their size and date. Pick something from Home, paste a link, or browse the web.';

  @override
  String noSearchResults(String query) {
    return 'No files match \"$query\"';
  }

  @override
  String get noSearchResultsBody =>
      'Search looks at the title, the file type and where the file came from.';

  @override
  String noKindFiles(String kind) {
    return 'No $kind yet';
  }

  @override
  String noKindFilesBody(String kind) {
    return 'Nothing in the library is a $kind right now.';
  }

  @override
  String get showEveryFile => 'Show every file';

  @override
  String get shareSheetFailed => 'Could not open the share sheet';

  @override
  String get closeSearch => 'Close search';

  @override
  String get filterAudio => 'Audio';

  @override
  String removedFromLibrary(String title) {
    return 'Removed \"$title\" from My Files. The file stays in Downloads.';
  }

  @override
  String removedFromLibraryMany(num count) {
    return 'Removed $count files from My Files. The ones in Downloads stay on your phone.';
  }

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get speedNormal => 'Normal (1x)';

  @override
  String get queueTitle => 'Queue';

  @override
  String queueCount(String count) {
    return '$count in queue';
  }

  @override
  String get queueNowPlaying => 'Now playing';

  @override
  String get queueRemove => 'Remove from queue';

  @override
  String get queueEmpty => 'Nothing queued yet.';

  @override
  String upNext(String title) {
    return 'Up next: $title';
  }

  @override
  String stillDownloadingPercent(String percent) {
    return 'Still downloading ($percent%). It plays when the download finishes.';
  }

  @override
  String get stillDownloading =>
      'Still downloading. It plays when the download finishes.';

  @override
  String get fileMissing =>
      'The file is missing from this device. It may have been deleted or moved.';

  @override
  String get noFileForDownload => 'This download has no file on the device.';

  @override
  String get fileUnreadable => 'The file could not be opened.';

  @override
  String get downloadIncomplete =>
      'This download did not finish. Resume it from My Files to play it.';

  @override
  String get playbackFailed => 'This file could not be played.';
}
