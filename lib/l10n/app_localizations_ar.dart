// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'SnapMedia';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navLink => 'رابط';

  @override
  String get navBrowser => 'المتصفح';

  @override
  String get navMyFiles => 'ملفاتي';

  @override
  String get navMe => 'حسابي';

  @override
  String get addedToDownloadQueue => 'تمت الإضافة إلى قائمة التنزيل';

  @override
  String get view => 'عرض';

  @override
  String get cancel => 'إلغاء';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get clear => 'مسح';

  @override
  String get play => 'تشغيل';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get resume => 'استئناف';

  @override
  String get next => 'التالي';

  @override
  String get previous => 'السابق';

  @override
  String get download => 'تنزيل';

  @override
  String get closePlayer => 'إغلاق المشغل';

  @override
  String get loop => 'تكرار';

  @override
  String get rewind10s => 'رجوع 10 ثوانٍ';

  @override
  String get forward10s => 'تقديم 10 ثوانٍ';

  @override
  String get toggleRotation => 'تبديل اتجاه الشاشة';

  @override
  String get minimizeToMiniPlayer => 'تصغير إلى المشغل المصغر';

  @override
  String get noMediaSelected => 'لم يتم اختيار وسائط';

  @override
  String get downloadFailed => 'فشل التنزيل';

  @override
  String get unknownSize => 'حجم غير معروف';

  @override
  String get siteFallback => 'موقع';

  @override
  String get webFallback => 'ويب';

  @override
  String get snapmediaDownload => 'تنزيل من SnapMedia';

  @override
  String get thatLink => 'هذا الرابط';

  @override
  String megabytesPerSecond(String value) {
    return '$value MB/s';
  }

  @override
  String kilobytesPerSecond(String value) {
    return '$value KB/s';
  }

  @override
  String get switchToLightMode => 'التبديل إلى الوضع الفاتح';

  @override
  String get switchToNightMode => 'التبديل إلى الوضع الليلي';

  @override
  String get myFilesTitle => 'ملفاتي';

  @override
  String downloadingTab(int count) {
    return 'قيد التنزيل ($count)';
  }

  @override
  String downloadedTab(int count) {
    return 'تم تنزيلها ($count)';
  }

  @override
  String get noActiveDownloads => 'لا يوجد تنزيل نشط';

  @override
  String get noActiveDownloadsBody =>
      'اختر أي فيديو أو مقطع من الرئيسية أو المتصفح لبدء التنزيل.';

  @override
  String itemsInQueue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر في الانتظار',
      many: '$count عنصرًا في الانتظار',
      few: '$count عناصر في الانتظار',
      two: 'عنصران في الانتظار',
      one: 'عنصر واحد في الانتظار',
      zero: 'لا عناصر في الانتظار',
    );
    return '$_temp0';
  }

  @override
  String get pauseAll => 'إيقاف الكل مؤقتًا';

  @override
  String get resumeAll => 'استئناف الكل';

  @override
  String get filterAll => 'الكل';

  @override
  String get filterVideo => 'فيديو';

  @override
  String get noOfflineFiles =>
      'لا توجد ملفات محفوظة على الجهاز في هذا العرض بعد.';

  @override
  String get deleteFile => 'حذف الملف';

  @override
  String get statusQueued => 'في الانتظار';

  @override
  String get statusWaitingForWifi => 'بانتظار Wi-Fi';

  @override
  String get statusPaused => 'متوقف مؤقتًا';

  @override
  String get statusExtractingAudio => 'جارٍ استخراج الصوت...';

  @override
  String get statusCompleted => 'مكتمل';

  @override
  String get statusCanceled => 'ملغي';

  @override
  String fileMeta(String container, String size) {
    return '$container • $size';
  }

  @override
  String get settingsTitle => 'حسابي والإعدادات';

  @override
  String get unlimited => 'بلا حدود';

  @override
  String get maxSpeedTitle => 'أقصى سرعة تنزيل';

  @override
  String get maxConcurrentTitle => 'أقصى عدد تنزيلات متزامنة';

  @override
  String simultaneousDownloads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تنزيل متزامن',
      many: '$count تنزيلًا متزامنًا',
      few: '$count تنزيلات متزامنة',
      two: 'تنزيلان متزامنان',
      one: 'تنزيل واحد متزامن',
    );
    return '$_temp0';
  }

  @override
  String get offlineMediaStorage => 'مساحة الوسائط على الجهاز';

  @override
  String get refreshStorageTotal => 'تحديث إجمالي المساحة';

  @override
  String storageSummary(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملف',
      many: '$count ملفًا',
      few: '$count ملفات',
      two: 'ملفان',
      one: 'ملف واحد',
      zero: 'لا ملفات',
    );
    return '$_temp0 · $size';
  }

  @override
  String get appearance => 'المظهر';

  @override
  String get nightMode => 'الوضع الليلي';

  @override
  String get darkThemeActive => 'المظهر الداكن مفعّل';

  @override
  String get lightThemeActive => 'المظهر الفاتح مفعّل';

  @override
  String get downloadManager => 'مدير التنزيلات';

  @override
  String get wifiOnlyDownloads => 'التنزيل على Wi-Fi فقط';

  @override
  String get wifiOnlySubtitle => 'إيقاف التنزيلات الجديدة حتى يتوفر Wi-Fi';

  @override
  String get maxSpeedLimit => 'حد السرعة الأقصى';

  @override
  String get concurrentDownloads => 'التنزيلات المتزامنة';

  @override
  String parallelTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مهمة متوازية',
      many: '$count مهمة متوازية',
      few: '$count مهام متوازية',
      two: 'مهمتان متوازيتان',
      one: 'مهمة واحدة متوازية',
    );
    return '$_temp0';
  }

  @override
  String get aboutSection => 'حول التطبيق';

  @override
  String aboutVersion(String version) {
    return 'SnapMedia v$version (نسخة الوسائط المفتوحة)';
  }

  @override
  String get aboutBody =>
      'مصمم للتشغيل بلا اتصال للوسائط المسموح بتنزيلها: بث صوت وفيديو HTML5 مباشر بدون DRM من أي صفحة تفتحها في المتصفح.';

  @override
  String get linkTitle => 'تنزيل من رابط';

  @override
  String get linkIntro =>
      'الصق رابطًا من YouTube أو X أو TikTok أو Facebook. يقرأ SnapMedia الصيغ التي يعلنها الموقع نفسه، ثم ينزّل الصيغة التي تختارها. بعض فيديوهات YouTube تطلب منك تسجيل الدخول قبل أن تعطي جودات الفيديو، وحينها يخبرك SnapMedia بذلك بدلًا من التنزيل.';

  @override
  String get pasteLinkFirst => 'الصق رابطًا أولًا.';

  @override
  String get couldNotReadLink => 'لم نتمكن من قراءة هذا الرابط.';

  @override
  String couldNotStartDownload(String error) {
    return 'لم نتمكن من بدء التنزيل: $error';
  }

  @override
  String downloadingFormat(String format) {
    return 'جارٍ تنزيل $format';
  }

  @override
  String get openMediaBrowser => 'متصفح الوسائط المفتوحة';

  @override
  String readingFormats(String site) {
    return 'جارٍ قراءة صيغ $site بالمستخرج';
  }

  @override
  String extractorFailed(String site, String error) {
    return '$site يحتاج المستخرج، لكنه فشل: $error';
  }

  @override
  String noFormatsFrom(String site) {
    return '$site لم يُرجع أي صيغة قابلة للتنزيل.';
  }

  @override
  String detectedAudio(String container) {
    return 'صوت $container مكتشف';
  }

  @override
  String detectedVideo(String container) {
    return 'فيديو $container مكتشف';
  }

  @override
  String get extractAudioM4a => 'استخراج الصوت (M4A)';

  @override
  String get noDetectedMedia =>
      'لم يتم اكتشاف فيديو أو صوت HTML5 قابل للتنزيل بعد. ابدأ تشغيل فيديو على الصفحة أو اضغط فحص.';

  @override
  String downloadCount(int count) {
    return 'تنزيل ($count)';
  }

  @override
  String get scanMedia => 'فحص الوسائط';

  @override
  String readingSite(String site) {
    return 'جارٍ قراءة $site';
  }

  @override
  String get backTooltip => 'رجوع';

  @override
  String get forwardTooltip => 'تقدّم';

  @override
  String get scanPageTooltip => 'فحص الصفحة بحثًا عن وسائط';

  @override
  String get reloadTooltip => 'إعادة تحميل';

  @override
  String get urlHint => 'أدخل رابطًا أو ابحث في الويب';

  @override
  String get fetchingFormats => 'جارٍ جلب الصيغ المتاحة...';

  @override
  String get noStreamsFound =>
      'لم نجد ملف فيديو أو صوت أو صورة قابلًا للتنزيل لهذا العنصر.';

  @override
  String get musicAndAudio => 'موسيقى وصوت';

  @override
  String get videoResolution => 'دقة الفيديو';

  @override
  String get selectFormat => 'اختر صيغة';

  @override
  String downloadFormat(String label, String size) {
    return 'تنزيل $label ($size)';
  }

  @override
  String downloadFormatNoSize(String label) {
    return 'تنزيل $label';
  }

  @override
  String get pasteHttpLink => 'الصق رابطًا يبدأ بـ http:// أو https://';

  @override
  String get urlFieldHint => 'الصق رابط فيديو أو صوت';

  @override
  String get close => 'إغلاق';

  @override
  String get linkDidNotResolve => 'هذا الرابط لم يُحل';

  @override
  String get openInAppBrowser => 'فتح في المتصفح داخل التطبيق';

  @override
  String get pasteNothing => 'لا شيء للصق. انسخ رابط فيديو أو صوت أولًا.';

  @override
  String get pasteNotLink =>
      'هذا ليس رابطًا. انسخ رابطًا يبدأ بـ http:// أو https://.';

  @override
  String get pasteFromClipboard => 'الصق رابطًا من الحافظة';

  @override
  String get getThisFile => 'احصل على هذا الملف';

  @override
  String get getFile => 'احصل على الملف';

  @override
  String get directLinkDetected => 'تم اكتشاف رابط مباشر';

  @override
  String get nothingDownloadingYet => 'لا يوجد تنزيل بعد';

  @override
  String get nothingDownloadingBody =>
      'الصق رابطًا في الأعلى، أو افتح أي صفحة في المتصفح داخل التطبيق ونزّل ما يجده. تظهر الملفات المحفوظة هنا وفي ملفاتي.';

  @override
  String get pasteLink => 'الصق رابطًا';

  @override
  String get seeAll => 'عرض الكل';

  @override
  String get recentlySaved => 'محفوظة حديثًا';

  @override
  String get sitesSnapmediaReads => 'مواقع يستطيع SnapMedia قراءتها';

  @override
  String get sitesSubtitle =>
      'تبويب رابط يسأل هذه المواقع عن صيغها الحقيقية بدلًا من البحث عن ملف فيديو عادي.';

  @override
  String get filterPhotos => 'صور';

  @override
  String get photos => 'صور';

  @override
  String get cancelDownload => 'إلغاء التنزيل';

  @override
  String get tryAgain => 'حاول مرة أخرى';

  @override
  String foundOnPage(int count) {
    return '$count على الصفحة';
  }

  @override
  String downloadingCount(int count) {
    return '$count قيد التنزيل';
  }

  @override
  String downloadsCount(int count) {
    return 'التنزيلات ($count)';
  }

  @override
  String get videoSection => 'فيديو';

  @override
  String get audioOnly => 'صوت فقط';

  @override
  String get recommended => 'مُقترح';

  @override
  String get statusWaitingInQueue => 'في الانتظار';

  @override
  String get statusConvertingAudio => 'جارٍ التحويل إلى صوت';

  @override
  String savedWithSize(String size) {
    return 'محفوظ  •  $size';
  }

  @override
  String get etaUnderSecond => 'أقل من ثانية';

  @override
  String etaSeconds(String value) {
    return 'باقٍ $value ث';
  }

  @override
  String etaMinutes(String value) {
    return 'باقٍ $value دقيقة';
  }

  @override
  String etaHours(String value) {
    return 'باقٍ $value ساعة';
  }

  @override
  String get failureUnknownLink =>
      'SnapMedia مش عارف اللينك ده. الصق رابط صفحة فيها فيديو، أو لينك مباشر لملف ميديا.';

  @override
  String get failureExtractorFailed =>
      'المستخرج ماقدرش يقرا اللينك ده. جرّب تاني، أو افتح الصفحة في تبويب المتصفح.';

  @override
  String get failureLinkExpired =>
      'اللينك مش شغّال. جرّب تجيب لينك جديد من المصدر.';

  @override
  String get failureNetwork => 'مفيش اتصال دلوقتي. اتأكد من الشبكة وجرّب تاني.';

  @override
  String get failureNoSpace =>
      'مفيش مساحة كافية على الجهاز. امسح شوية ملفات وجرّب تاني.';

  @override
  String get failurePermission =>
      'SnapMedia مش مسموح له يكتب على التخزين. اسمح له من إعدادات الجهاز وجرّب تاني.';

  @override
  String get failureUnknown => 'التنزيل فشل. جرّب تاني.';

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
