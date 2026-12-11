import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SnapMedia'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get navLink;

  /// No description provided for @navBrowser.
  ///
  /// In en, this message translates to:
  /// **'Browser'**
  String get navBrowser;

  /// No description provided for @navMyFiles.
  ///
  /// In en, this message translates to:
  /// **'My Files'**
  String get navMyFiles;

  /// No description provided for @navMe.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get navMe;

  /// No description provided for @addedToDownloadQueue.
  ///
  /// In en, this message translates to:
  /// **'Added to download queue'**
  String get addedToDownloadQueue;

  /// No description provided for @view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get view;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @closePlayer.
  ///
  /// In en, this message translates to:
  /// **'Close player'**
  String get closePlayer;

  /// No description provided for @loop.
  ///
  /// In en, this message translates to:
  /// **'Loop'**
  String get loop;

  /// No description provided for @rewind10s.
  ///
  /// In en, this message translates to:
  /// **'Rewind 10s'**
  String get rewind10s;

  /// No description provided for @forward10s.
  ///
  /// In en, this message translates to:
  /// **'Forward 10s'**
  String get forward10s;

  /// No description provided for @toggleRotation.
  ///
  /// In en, this message translates to:
  /// **'Toggle rotation'**
  String get toggleRotation;

  /// No description provided for @minimizeToMiniPlayer.
  ///
  /// In en, this message translates to:
  /// **'Minimize to Mini-Player'**
  String get minimizeToMiniPlayer;

  /// No description provided for @noMediaSelected.
  ///
  /// In en, this message translates to:
  /// **'No media selected'**
  String get noMediaSelected;

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @unknownSize.
  ///
  /// In en, this message translates to:
  /// **'Unknown size'**
  String get unknownSize;

  /// No description provided for @siteFallback.
  ///
  /// In en, this message translates to:
  /// **'Site'**
  String get siteFallback;

  /// No description provided for @webFallback.
  ///
  /// In en, this message translates to:
  /// **'Web'**
  String get webFallback;

  /// No description provided for @snapmediaDownload.
  ///
  /// In en, this message translates to:
  /// **'SnapMedia download'**
  String get snapmediaDownload;

  /// No description provided for @thatLink.
  ///
  /// In en, this message translates to:
  /// **'That link'**
  String get thatLink;

  /// No description provided for @megabytesPerSecond.
  ///
  /// In en, this message translates to:
  /// **'{value} MB/s'**
  String megabytesPerSecond(String value);

  /// No description provided for @kilobytesPerSecond.
  ///
  /// In en, this message translates to:
  /// **'{value} KB/s'**
  String kilobytesPerSecond(String value);

  /// No description provided for @switchToLightMode.
  ///
  /// In en, this message translates to:
  /// **'Switch to light mode'**
  String get switchToLightMode;

  /// No description provided for @switchToNightMode.
  ///
  /// In en, this message translates to:
  /// **'Switch to night mode'**
  String get switchToNightMode;

  /// No description provided for @myFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'My Files'**
  String get myFilesTitle;

  /// No description provided for @downloadingTab.
  ///
  /// In en, this message translates to:
  /// **'Downloading ({count})'**
  String downloadingTab(int count);

  /// No description provided for @downloadedTab.
  ///
  /// In en, this message translates to:
  /// **'Downloaded ({count})'**
  String downloadedTab(int count);

  /// No description provided for @noActiveDownloads.
  ///
  /// In en, this message translates to:
  /// **'No active downloads'**
  String get noActiveDownloads;

  /// No description provided for @noActiveDownloadsBody.
  ///
  /// In en, this message translates to:
  /// **'Pick any video or track from Home or Browser to start downloading.'**
  String get noActiveDownloadsBody;

  /// No description provided for @itemsInQueue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item in queue} other{{count} items in queue}}'**
  String itemsInQueue(int count);

  /// No description provided for @pauseAll.
  ///
  /// In en, this message translates to:
  /// **'Pause All'**
  String get pauseAll;

  /// No description provided for @resumeAll.
  ///
  /// In en, this message translates to:
  /// **'Resume All'**
  String get resumeAll;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get filterVideo;

  /// No description provided for @noOfflineFiles.
  ///
  /// In en, this message translates to:
  /// **'No offline files in this view yet.'**
  String get noOfflineFiles;

  /// No description provided for @deleteFile.
  ///
  /// In en, this message translates to:
  /// **'Delete file'**
  String get deleteFile;

  /// No description provided for @statusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get statusQueued;

  /// No description provided for @statusWaitingForWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi'**
  String get statusWaitingForWifi;

  /// No description provided for @statusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get statusPaused;

  /// No description provided for @statusExtractingAudio.
  ///
  /// In en, this message translates to:
  /// **'Extracting Audio...'**
  String get statusExtractingAudio;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get statusCompleted;

  /// No description provided for @statusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get statusCanceled;

  /// No description provided for @fileMeta.
  ///
  /// In en, this message translates to:
  /// **'{container} • {size}'**
  String fileMeta(String container, String size);

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Me & Settings'**
  String get settingsTitle;

  /// No description provided for @unlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get unlimited;

  /// No description provided for @maxSpeedTitle.
  ///
  /// In en, this message translates to:
  /// **'Max Download Speed'**
  String get maxSpeedTitle;

  /// No description provided for @maxConcurrentTitle.
  ///
  /// In en, this message translates to:
  /// **'Max Concurrent Downloads'**
  String get maxConcurrentTitle;

  /// No description provided for @simultaneousDownloads.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 simultaneous download} other{{count} simultaneous downloads}}'**
  String simultaneousDownloads(int count);

  /// No description provided for @offlineMediaStorage.
  ///
  /// In en, this message translates to:
  /// **'Offline Media Storage'**
  String get offlineMediaStorage;

  /// No description provided for @refreshStorageTotal.
  ///
  /// In en, this message translates to:
  /// **'Refresh storage total'**
  String get refreshStorageTotal;

  /// No description provided for @storageSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}} · {size}'**
  String storageSummary(int count, String size);

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @nightMode.
  ///
  /// In en, this message translates to:
  /// **'Night Mode'**
  String get nightMode;

  /// No description provided for @darkThemeActive.
  ///
  /// In en, this message translates to:
  /// **'Dark obsidian theme active'**
  String get darkThemeActive;

  /// No description provided for @lightThemeActive.
  ///
  /// In en, this message translates to:
  /// **'Standard light theme active'**
  String get lightThemeActive;

  /// No description provided for @downloadManager.
  ///
  /// In en, this message translates to:
  /// **'Download Manager'**
  String get downloadManager;

  /// No description provided for @wifiOnlyDownloads.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi Only Downloads'**
  String get wifiOnlyDownloads;

  /// No description provided for @wifiOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hold new downloads until Wi-Fi is available'**
  String get wifiOnlySubtitle;

  /// No description provided for @maxSpeedLimit.
  ///
  /// In en, this message translates to:
  /// **'Max Speed Limit'**
  String get maxSpeedLimit;

  /// No description provided for @concurrentDownloads.
  ///
  /// In en, this message translates to:
  /// **'Concurrent Downloads'**
  String get concurrentDownloads;

  /// No description provided for @parallelTasks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 parallel task} other{{count} parallel tasks}}'**
  String parallelTasks(int count);

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'SnapMedia v{version} (Open Media Edition)'**
  String aboutVersion(String version);

  /// No description provided for @aboutBody.
  ///
  /// In en, this message translates to:
  /// **'Built for offline playback of media you are allowed to download: direct non-DRM HTML5 audio and video streams from any page you open in the browser.'**
  String get aboutBody;

  /// No description provided for @linkTitle.
  ///
  /// In en, this message translates to:
  /// **'Download from a link'**
  String get linkTitle;

  /// No description provided for @linkIntro.
  ///
  /// In en, this message translates to:
  /// **'Paste a link from YouTube, X, TikTok or Facebook. SnapMedia reads the formats the site itself reports, then downloads the one you pick. Some YouTube videos ask you to sign in before they will hand over their streams, and SnapMedia says so instead of downloading.'**
  String get linkIntro;

  /// No description provided for @pasteLinkFirst.
  ///
  /// In en, this message translates to:
  /// **'Paste a link first.'**
  String get pasteLinkFirst;

  /// No description provided for @couldNotReadLink.
  ///
  /// In en, this message translates to:
  /// **'Could not read that link.'**
  String get couldNotReadLink;

  /// No description provided for @couldNotStartDownload.
  ///
  /// In en, this message translates to:
  /// **'Could not start that download: {error}'**
  String couldNotStartDownload(String error);

  /// No description provided for @downloadingFormat.
  ///
  /// In en, this message translates to:
  /// **'Downloading {format}'**
  String downloadingFormat(String format);

  /// No description provided for @openMediaBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open Media Browser'**
  String get openMediaBrowser;

  /// No description provided for @readingFormats.
  ///
  /// In en, this message translates to:
  /// **'Reading {site} formats with the extractor'**
  String readingFormats(String site);

  /// No description provided for @extractorFailed.
  ///
  /// In en, this message translates to:
  /// **'{site} needs the extractor, which failed: {error}'**
  String extractorFailed(String site, String error);

  /// No description provided for @noFormatsFrom.
  ///
  /// In en, this message translates to:
  /// **'{site} returned no downloadable formats.'**
  String noFormatsFrom(String site);

  /// No description provided for @detectedAudio.
  ///
  /// In en, this message translates to:
  /// **'Detected {container} Audio'**
  String detectedAudio(String container);

  /// No description provided for @detectedVideo.
  ///
  /// In en, this message translates to:
  /// **'Detected {container} Video'**
  String detectedVideo(String container);

  /// No description provided for @extractAudioM4a.
  ///
  /// In en, this message translates to:
  /// **'Extract Audio (M4A)'**
  String get extractAudioM4a;

  /// No description provided for @noDetectedMedia.
  ///
  /// In en, this message translates to:
  /// **'No downloadable HTML5 video/audio detected yet. Start playing a video on the page or tap Scan.'**
  String get noDetectedMedia;

  /// No description provided for @downloadCount.
  ///
  /// In en, this message translates to:
  /// **'Download ({count})'**
  String downloadCount(int count);

  /// No description provided for @scanMedia.
  ///
  /// In en, this message translates to:
  /// **'Scan Media'**
  String get scanMedia;

  /// No description provided for @readingSite.
  ///
  /// In en, this message translates to:
  /// **'Reading {site}'**
  String readingSite(String site);

  /// No description provided for @backTooltip.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backTooltip;

  /// No description provided for @forwardTooltip.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get forwardTooltip;

  /// No description provided for @scanPageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Scan page for media'**
  String get scanPageTooltip;

  /// No description provided for @reloadTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get reloadTooltip;

  /// No description provided for @urlHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a URL or search the web'**
  String get urlHint;

  /// No description provided for @fetchingFormats.
  ///
  /// In en, this message translates to:
  /// **'Fetching available formats...'**
  String get fetchingFormats;

  /// No description provided for @noStreamsFound.
  ///
  /// In en, this message translates to:
  /// **'No downloadable video, audio or photo file was found for this item.'**
  String get noStreamsFound;

  /// No description provided for @musicAndAudio.
  ///
  /// In en, this message translates to:
  /// **'Music & Audio'**
  String get musicAndAudio;

  /// No description provided for @videoResolution.
  ///
  /// In en, this message translates to:
  /// **'Video Resolution'**
  String get videoResolution;

  /// No description provided for @selectFormat.
  ///
  /// In en, this message translates to:
  /// **'Select a format'**
  String get selectFormat;

  /// No description provided for @downloadFormat.
  ///
  /// In en, this message translates to:
  /// **'Download {label} ({size})'**
  String downloadFormat(String label, String size);

  /// No description provided for @downloadFormatNoSize.
  ///
  /// In en, this message translates to:
  /// **'Download {label}'**
  String downloadFormatNoSize(String label);

  /// No description provided for @pasteHttpLink.
  ///
  /// In en, this message translates to:
  /// **'Paste a link that starts with http:// or https://'**
  String get pasteHttpLink;

  /// No description provided for @urlFieldHint.
  ///
  /// In en, this message translates to:
  /// **'Paste a video or audio link'**
  String get urlFieldHint;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @linkDidNotResolve.
  ///
  /// In en, this message translates to:
  /// **'That link did not resolve'**
  String get linkDidNotResolve;

  /// No description provided for @openInAppBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in the in-app browser'**
  String get openInAppBrowser;

  /// No description provided for @pasteNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to paste. Copy a video or audio link first.'**
  String get pasteNothing;

  /// No description provided for @pasteNotLink.
  ///
  /// In en, this message translates to:
  /// **'That is not a link. Copy a URL that starts with http:// or https://.'**
  String get pasteNotLink;

  /// No description provided for @pasteFromClipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste a link from the clipboard'**
  String get pasteFromClipboard;

  /// No description provided for @getThisFile.
  ///
  /// In en, this message translates to:
  /// **'Get this file'**
  String get getThisFile;

  /// No description provided for @getFile.
  ///
  /// In en, this message translates to:
  /// **'Get file'**
  String get getFile;

  /// No description provided for @directLinkDetected.
  ///
  /// In en, this message translates to:
  /// **'Direct link detected'**
  String get directLinkDetected;

  /// No description provided for @nothingDownloadingYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing downloading yet'**
  String get nothingDownloadingYet;

  /// No description provided for @nothingDownloadingBody.
  ///
  /// In en, this message translates to:
  /// **'Paste a link above, or open any page in the in-app browser and download what it finds. Saved files appear here and in My Files.'**
  String get nothingDownloadingBody;

  /// No description provided for @pasteLink.
  ///
  /// In en, this message translates to:
  /// **'Paste a link'**
  String get pasteLink;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @recentlySaved.
  ///
  /// In en, this message translates to:
  /// **'Recently saved'**
  String get recentlySaved;

  /// No description provided for @sitesSnapmediaReads.
  ///
  /// In en, this message translates to:
  /// **'Sites SnapMedia can read'**
  String get sitesSnapmediaReads;

  /// No description provided for @sitesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The Link tab asks these sites for their real formats instead of looking for a plain video file.'**
  String get sitesSubtitle;

  /// No description provided for @filterPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get filterPhotos;

  /// No description provided for @photos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get photos;

  /// No description provided for @cancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get cancelDownload;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @foundOnPage.
  ///
  /// In en, this message translates to:
  /// **'{count} found on the page'**
  String foundOnPage(int count);

  /// No description provided for @downloadingCount.
  ///
  /// In en, this message translates to:
  /// **'{count} downloading'**
  String downloadingCount(int count);

  /// No description provided for @downloadsCount.
  ///
  /// In en, this message translates to:
  /// **'Downloads ({count})'**
  String downloadsCount(int count);

  /// No description provided for @videoSection.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get videoSection;

  /// No description provided for @audioOnly.
  ///
  /// In en, this message translates to:
  /// **'Audio only'**
  String get audioOnly;

  /// No description provided for @recommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get recommended;

  /// No description provided for @chooseQuality.
  ///
  /// In en, this message translates to:
  /// **'Choose quality'**
  String get chooseQuality;

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get homeTitle;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Paste, pick a quality, done'**
  String get homeSubtitle;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @withSound.
  ///
  /// In en, this message translates to:
  /// **'with sound'**
  String get withSound;

  /// No description provided for @qualityUltraHd.
  ///
  /// In en, this message translates to:
  /// **'4K'**
  String get qualityUltraHd;

  /// No description provided for @qualityFullHd.
  ///
  /// In en, this message translates to:
  /// **'Full HD'**
  String get qualityFullHd;

  /// No description provided for @qualityHd.
  ///
  /// In en, this message translates to:
  /// **'HD'**
  String get qualityHd;

  /// No description provided for @qualitySd.
  ///
  /// In en, this message translates to:
  /// **'SD'**
  String get qualitySd;

  /// No description provided for @statusWaitingInQueue.
  ///
  /// In en, this message translates to:
  /// **'Waiting in queue'**
  String get statusWaitingInQueue;

  /// No description provided for @statusConvertingAudio.
  ///
  /// In en, this message translates to:
  /// **'Converting to audio'**
  String get statusConvertingAudio;

  /// No description provided for @savedWithSize.
  ///
  /// In en, this message translates to:
  /// **'Saved  •  {size}'**
  String savedWithSize(String size);

  /// No description provided for @etaUnderSecond.
  ///
  /// In en, this message translates to:
  /// **'under a second left'**
  String get etaUnderSecond;

  /// No description provided for @etaSeconds.
  ///
  /// In en, this message translates to:
  /// **'{value}s left'**
  String etaSeconds(String value);

  /// No description provided for @etaMinutes.
  ///
  /// In en, this message translates to:
  /// **'{value} min left'**
  String etaMinutes(String value);

  /// No description provided for @etaHours.
  ///
  /// In en, this message translates to:
  /// **'{value} h left'**
  String etaHours(String value);

  /// No description provided for @failureUnknownLink.
  ///
  /// In en, this message translates to:
  /// **'SnapMedia does not recognise that link. Paste a link to a page with a video on it, or a direct link to a media file.'**
  String get failureUnknownLink;

  /// No description provided for @failureExtractorFailed.
  ///
  /// In en, this message translates to:
  /// **'The extractor could not read that link. Try again, or open the page in the browser tab.'**
  String get failureExtractorFailed;

  /// No description provided for @failureLinkExpired.
  ///
  /// In en, this message translates to:
  /// **'That link no longer works. Get a fresh link from the site.'**
  String get failureLinkExpired;

  /// No description provided for @failureNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. Check your network and try again.'**
  String get failureNetwork;

  /// No description provided for @failureNoSpace.
  ///
  /// In en, this message translates to:
  /// **'There is not enough space on the device. Free some space and try again.'**
  String get failureNoSpace;

  /// No description provided for @failurePermission.
  ///
  /// In en, this message translates to:
  /// **'SnapMedia is not allowed to write to storage. Allow it in the device settings and try again.'**
  String get failurePermission;

  /// No description provided for @failureUnknown.
  ///
  /// In en, this message translates to:
  /// **'That download failed. Try again.'**
  String get failureUnknown;

  /// No description provided for @sortFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Sort files'**
  String get sortFilesTitle;

  /// No description provided for @sortByField.
  ///
  /// In en, this message translates to:
  /// **'Sort by {field}'**
  String sortByField(String field);

  /// No description provided for @sortByDate.
  ///
  /// In en, this message translates to:
  /// **'Date added'**
  String get sortByDate;

  /// No description provided for @sortBySize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get sortBySize;

  /// No description provided for @sortByName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortByName;

  /// No description provided for @sortByType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get sortByType;

  /// No description provided for @sortDateDetail.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get sortDateDetail;

  /// No description provided for @sortSizeDetail.
  ///
  /// In en, this message translates to:
  /// **'Largest first'**
  String get sortSizeDetail;

  /// No description provided for @sortNameDetail.
  ///
  /// In en, this message translates to:
  /// **'A to Z'**
  String get sortNameDetail;

  /// No description provided for @sortTypeDetail.
  ///
  /// In en, this message translates to:
  /// **'Videos, then audio, then photos'**
  String get sortTypeDetail;

  /// No description provided for @searchDownloads.
  ///
  /// In en, this message translates to:
  /// **'Search downloaded files'**
  String get searchDownloads;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @selectEveryFile.
  ///
  /// In en, this message translates to:
  /// **'Select every file in view'**
  String get selectEveryFile;

  /// No description provided for @stopSelecting.
  ///
  /// In en, this message translates to:
  /// **'Stop selecting'**
  String get stopSelecting;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 selected} other{{count} selected}}'**
  String selectedCount(num count);

  /// No description provided for @shareSelection.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareSelection;

  /// No description provided for @deleteSelection.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteSelection;

  /// No description provided for @undoDelete.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoDelete;

  /// No description provided for @deletedFile.
  ///
  /// In en, this message translates to:
  /// **'Deleted \"{title}\"'**
  String deletedFile(String title);

  /// No description provided for @deletedFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted 1 file} other{Deleted {count} files}}'**
  String deletedFiles(num count);

  /// No description provided for @filesSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file • {size}} other{{count} files • {size}}}'**
  String filesSummary(num count, String size);

  /// No description provided for @fileKindVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get fileKindVideo;

  /// No description provided for @fileKindAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get fileKindAudio;

  /// No description provided for @fileKindPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get fileKindPhoto;

  /// No description provided for @fileActions.
  ///
  /// In en, this message translates to:
  /// **'Actions for {title}'**
  String fileActions(String title);

  /// No description provided for @fileDate.
  ///
  /// In en, this message translates to:
  /// **'{date}'**
  String fileDate(DateTime date);

  /// No description provided for @noFilesYet.
  ///
  /// In en, this message translates to:
  /// **'No files yet'**
  String get noFilesYet;

  /// No description provided for @noFilesYetBody.
  ///
  /// In en, this message translates to:
  /// **'Finished downloads land here with their size and date. Pick something from Home, paste a link, or browse the web.'**
  String get noFilesYetBody;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No files match \"{query}\"'**
  String noSearchResults(String query);

  /// No description provided for @noSearchResultsBody.
  ///
  /// In en, this message translates to:
  /// **'Search looks at the title, the file type and where the file came from.'**
  String get noSearchResultsBody;

  /// No description provided for @noKindFiles.
  ///
  /// In en, this message translates to:
  /// **'No {kind} yet'**
  String noKindFiles(String kind);

  /// No description provided for @noKindFilesBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing in the library is a {kind} right now.'**
  String noKindFilesBody(String kind);

  /// No description provided for @showEveryFile.
  ///
  /// In en, this message translates to:
  /// **'Show every file'**
  String get showEveryFile;

  /// No description provided for @shareSheetFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the share sheet'**
  String get shareSheetFailed;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @filterAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get filterAudio;

  /// No description provided for @removedFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Removed \"{title}\" from My Files. The file stays in Downloads.'**
  String removedFromLibrary(String title);

  /// No description provided for @removedFromLibraryMany.
  ///
  /// In en, this message translates to:
  /// **'Removed {count} files from My Files. The ones in Downloads stay on your phone.'**
  String removedFromLibraryMany(num count);

  /// No description provided for @playbackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// No description provided for @speedNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal (1x)'**
  String get speedNormal;

  /// No description provided for @queueTitle.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queueTitle;

  /// No description provided for @queueCount.
  ///
  /// In en, this message translates to:
  /// **'{count} in queue'**
  String queueCount(String count);

  /// No description provided for @queueNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get queueNowPlaying;

  /// No description provided for @queueRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get queueRemove;

  /// No description provided for @queueEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing queued yet.'**
  String get queueEmpty;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next: {title}'**
  String upNext(String title);

  /// No description provided for @stillDownloadingPercent.
  ///
  /// In en, this message translates to:
  /// **'Still downloading ({percent}%). It plays when the download finishes.'**
  String stillDownloadingPercent(String percent);

  /// No description provided for @stillDownloading.
  ///
  /// In en, this message translates to:
  /// **'Still downloading. It plays when the download finishes.'**
  String get stillDownloading;

  /// No description provided for @fileMissing.
  ///
  /// In en, this message translates to:
  /// **'The file is missing from this device. It may have been deleted or moved.'**
  String get fileMissing;

  /// No description provided for @noFileForDownload.
  ///
  /// In en, this message translates to:
  /// **'This download has no file on the device.'**
  String get noFileForDownload;

  /// No description provided for @fileUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The file could not be opened.'**
  String get fileUnreadable;

  /// No description provided for @downloadIncomplete.
  ///
  /// In en, this message translates to:
  /// **'This download did not finish. Resume it from My Files to play it.'**
  String get downloadIncomplete;

  /// No description provided for @playbackFailed.
  ///
  /// In en, this message translates to:
  /// **'This file could not be played.'**
  String get playbackFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
