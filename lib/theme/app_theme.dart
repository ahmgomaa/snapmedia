import 'package:material_ui/material_ui.dart';

/// The app's visual language.
///
/// One place for colour, type, spacing and shape so every screen reads as the
/// same product: a dark downloader with a red accent, flat hairline cards and
/// tight, consistent corner radii.
///
/// Colour pairs here are checked by `test/ui_accessibility_test.dart`. If you
/// change a token, run that test before shipping the change.
class AppTheme {
  AppTheme._();

  // ---------------------------------------------------------------- brand
  /// Accent for icons, indicators, borders and selected states.
  /// 4.98:1 against [darkSurface], so it is legible as text too.
  static const Color primaryRed = Color(0xFFFF3B30);

  /// Fill for buttons that carry white text (5.48:1 with white).
  static const Color primaryRedDeep = Color(0xFFC92A21);

  /// Audio accent. 9.8:1 against [darkSurface].
  static const Color accentGold = Color(0xFFFFB800);

  /// "Saved" state on a finished download. 9.9:1 against [darkSurface].
  static const Color successGreen = Color(0xFF4ADE80);

  /// [successGreen] as text on a white card: 5.0:1, where the dark-mode
  /// green only reaches 1.7:1.
  static const Color successGreenLight = Color(0xFF15803D);

  /// [accentGold] as text on a white card: 5.5:1, where the dark-mode gold
  /// only reaches 1.8:1.
  static const Color accentGoldDeep = Color(0xFF8A6100);

  // ----------------------------------------------------------------- dark
  static const Color darkBackground = Color(0xFF0E1013);
  static const Color darkSurface = Color(0xFF171A20);
  static const Color darkSurfaceVariant = Color(0xFF22262F);
  static const Color darkHairline = Color(0xFF2B303B);
  static const Color darkTextPrimary = Color(0xFFF2F4F8);
  static const Color darkTextSecondary = Color(0xFF9AA3B2);

  // ---------------------------------------------------------------- light
  static const Color lightBackground = Color(0xFFF4F5F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFE9EBF1);
  static const Color lightHairline = Color(0xFFDDE1E9);
  static const Color lightTextPrimary = Color(0xFF12151B);
  static const Color lightTextSecondary = Color(0xFF5A6270);

  // -------------------------------------------------------------- spacing
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;

  /// Horizontal page gutter. Every screen section uses it.
  static const double gutter = space16;

  // ---------------------------------------------------------------- shape
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusPill = 999;

  /// Minimum size of anything a finger has to hit.
  static const double minTouchTarget = 48;

  static const double bottomBarHeight = 58;

  static ThemeData get darkTheme => _build(Brightness.dark);
  static ThemeData get lightTheme => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? darkBackground : lightBackground;
    final surface = isDark ? darkSurface : lightSurface;
    final surfaceVariant = isDark ? darkSurfaceVariant : lightSurfaceVariant;
    final hairline = isDark ? darkHairline : lightHairline;
    final textPrimary = isDark ? darkTextPrimary : lightTextPrimary;
    final textSecondary = isDark ? darkTextSecondary : lightTextSecondary;

    final scheme = ColorScheme(
      brightness: brightness,
      // The bright red is the accent on dark; on white it is only 3.25:1, so
      // light mode uses the deeper red for anything that carries text.
      primary: isDark ? primaryRed : primaryRedDeep,
      onPrimary: Colors.white,
      primaryContainer: primaryRedDeep,
      onPrimaryContainer: Colors.white,
      secondary: accentGold,
      onSecondary: Colors.black,
      secondaryContainer: surfaceVariant,
      onSecondaryContainer: textPrimary,
      error: isDark ? const Color(0xFFFF6B5E) : const Color(0xFFB3261E),
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerHighest: surfaceVariant,
      onSurfaceVariant: textSecondary,
      outline: hairline,
      outlineVariant: hairline,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: isDark ? lightSurface : darkSurface,
      onInverseSurface: isDark ? lightTextPrimary : darkTextPrimary,
      inversePrimary: primaryRedDeep,
    );

    // Two passes on purpose. The first ThemeData merges our type scale with the
    // platform typography, which is what gives every style a real font family
    // (and its Arabic coverage). Component themes below read `base.textTheme`,
    // not the raw scale, so buttons, chips and tiles inherit that family too.
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: _textTheme(textPrimary, textSecondary),
    );
    final text = base.textTheme;

    return base.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: surface,
      dividerColor: hairline,
      iconTheme: IconThemeData(color: textPrimary, size: 22),
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: textPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(color: hairline),
        ),
      ),
      dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceVariant,
        selectedColor: primaryRedDeep,
        disabledColor: surfaceVariant,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPill),
        ),
        padding: const EdgeInsets.symmetric(horizontal: space12, vertical: 0),
        labelStyle: text.labelLarge?.copyWith(color: textPrimary),
        secondaryLabelStyle: text.labelLarge?.copyWith(color: Colors.white),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceVariant,
        hintStyle: text.bodyMedium?.copyWith(color: textSecondary),
        labelStyle: text.bodyMedium?.copyWith(color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: space16,
          vertical: space12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: primaryRed, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryRedDeep,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceVariant,
          disabledForegroundColor: textSecondary,
          minimumSize: const Size(0, minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: space20),
          textStyle: text.labelLarge?.copyWith(color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size(0, minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: space12),
          textStyle: text.labelLarge?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(0, minTouchTarget),
          side: BorderSide(color: hairline),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(minTouchTarget, minTouchTarget),
          foregroundColor: textPrimary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? darkSurfaceVariant : const Color(0xFF23262E),
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: accentGold,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        elevation: 0,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLg)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall?.copyWith(color: textSecondary),
        minVerticalPadding: space12,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryRed,
        linearTrackColor: darkSurfaceVariant,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(color: hairline),
        ),
        textStyle: text.bodyMedium,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? darkSurfaceVariant : const Color(0xFF23262E),
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        textStyle: text.bodySmall?.copyWith(color: Colors.white),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(3),
        radius: const Radius.circular(radiusPill),
        thumbColor: WidgetStatePropertyAll(
          textSecondary.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  /// Type scale. No font family is named on purpose: the platform face (and its
  /// Arabic coverage) has to win, so nothing here may pin a Latin-only family.
  static TextTheme _textTheme(Color primary, Color secondary) {
    return TextTheme(
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.4,
        height: 1.2,
        color: primary,
      ),
      headlineSmall: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        height: 1.2,
        color: primary,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        height: 1.25,
        color: primary,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        height: 1.3,
        color: primary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: primary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: primary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: primary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        height: 1.2,
        color: primary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: secondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        height: 1.2,
        color: secondary,
      ),
    );
  }
}
