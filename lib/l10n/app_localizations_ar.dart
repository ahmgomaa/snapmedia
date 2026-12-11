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
      'الصق رابطًا من X أو TikTok أو Facebook. يقرأ SnapMedia الصيغ التي يعلنها الموقع نفسه، ثم ينزّل الصيغة التي تختارها. روابط YouTube لا تعمل بعد.';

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
  String get sortFilesTitle => 'ترتيب الملفات';

  @override
  String sortByField(String field) {
    return 'ترتيب حسب $field';
  }

  @override
  String get sortByDate => 'تاريخ الإضافة';

  @override
  String get sortBySize => 'حجم الملف';

  @override
  String get sortByName => 'الاسم';

  @override
  String get sortByType => 'النوع';

  @override
  String get sortDateDetail => 'الأحدث أولًا';

  @override
  String get sortSizeDetail => 'الأكبر أولًا';

  @override
  String get sortNameDetail => 'من الألف إلى الياء';

  @override
  String get sortTypeDetail => 'الفيديو ثم الصوت ثم الصور';

  @override
  String get searchDownloads => 'ابحث في الملفات المنزلة';

  @override
  String get clearSearch => 'مسح البحث';

  @override
  String get selectEveryFile => 'اختيار كل الملفات المعروضة';

  @override
  String get stopSelecting => 'إيقاف الاختيار';

  @override
  String selectedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم اختيار $count ملفات',
      one: 'تم اختيار ملف واحد',
    );
    return '$_temp0';
  }

  @override
  String get shareSelection => 'مشاركة';

  @override
  String get deleteSelection => 'حذف';

  @override
  String get undoDelete => 'تراجع';

  @override
  String deletedFile(String title) {
    return 'تم حذف \"$title\"';
  }

  @override
  String deletedFiles(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حذف $count ملفات',
      one: 'تم حذف ملف واحد',
    );
    return '$_temp0';
  }

  @override
  String filesSummary(num count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملفات • $size',
      one: 'ملف واحد • $size',
    );
    return '$_temp0';
  }

  @override
  String get fileKindVideo => 'فيديو';

  @override
  String get fileKindAudio => 'صوت';

  @override
  String get fileKindPhoto => 'صورة';

  @override
  String fileActions(String title) {
    return 'إجراءات $title';
  }

  @override
  String fileDate(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String get noFilesYet => 'لا توجد ملفات بعد';

  @override
  String get noFilesYetBody =>
      'تظهر الملفات المنزلة هنا مع حجمها وتاريخها. اختر شيئًا من الرئيسية، أو الصق رابطًا، أو تصفح الويب.';

  @override
  String noSearchResults(String query) {
    return 'لا توجد ملفات تطابق \"$query\"';
  }

  @override
  String get noSearchResultsBody =>
      'يبحث في العنوان ونوع الملف والمصدر الذي جاء منه.';

  @override
  String noKindFiles(String kind) {
    return 'لا توجد $kind بعد';
  }

  @override
  String noKindFilesBody(String kind) {
    return 'لا يوجد في المكتبة أي $kind الآن.';
  }

  @override
  String get showEveryFile => 'عرض كل الملفات';

  @override
  String get shareSheetFailed => 'تعذر فتح قائمة المشاركة';

  @override
  String get closeSearch => 'إغلاق البحث';

  @override
  String get filterAudio => 'صوت';
}
