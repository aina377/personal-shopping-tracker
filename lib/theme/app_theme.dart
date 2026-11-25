import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

/// "Midnight Iris": the one visual language shared by the student and the
/// administrator screens. Indigo and violet carry the brand; cyan and lilac
/// glow on the dark hero surfaces.
///
/// Every colour, gradient and shadow is declared here once, so a screen never
/// invents its own colour.
///
/// The app has a light and a dark appearance. Brand, accent and hero colours
/// are the same in both. The neutral colours (background, cards, text,
/// borders) come from the active [AppPalette], which [AppAppearance] switches
/// when the appearance changes.
@immutable
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.primaryDeep,
    required this.primarySoft,
    required this.primaryTint,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceHigh,
    required this.border,
    required this.borderStrong,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.hint,
    required this.disabledFill,
    required this.disabledInk,
    required this.track,
    required this.safe,
    required this.dangerSoft,
    required this.errorBorder,
    required this.shadowSoft,
    required this.shadowLifted,
  });

  final Brightness brightness;
  final Color primaryDeep;
  final Color primarySoft;
  final Color primaryTint;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceHigh;
  final Color border;
  final Color borderStrong;
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color hint;
  final Color disabledFill;
  final Color disabledInk;
  final Color track;
  final Color safe;
  final Color dangerSoft;
  final Color errorBorder;
  final List<BoxShadow> shadowSoft;
  final List<BoxShadow> shadowLifted;

  bool get isDark => brightness == Brightness.dark;

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    primaryDeep: Color(0xFF4F46E5),
    primarySoft: Color(0xFFEEF0FF),
    primaryTint: Color(0xFFF6F6FF),
    background: Color(0xFFF5F6FB),
    surface: Colors.white,
    surfaceAlt: Color(0xFFF7F8FC),
    surfaceHigh: Color(0xFFECEEF7),
    border: Color(0xFFE7E9F3),
    borderStrong: Color(0xFFD9DCEB),
    ink: Color(0xFF0F1131),
    inkSoft: Color(0xFF4A4E6E),
    muted: Color(0xFF8A8FAE),
    hint: Color(0xFFA7ACC4),
    disabledFill: Color(0xFFDDE0EE),
    disabledInk: Color(0xFF9196B3),
    track: Color(0xFFE6E8F2),
    safe: Color(0xFF4F46E5),
    dangerSoft: Color(0xFFFFF1F3),
    errorBorder: Color(0xFFF8A5B7),
    shadowSoft: [
      BoxShadow(
        color: Color(0x0F1E1B4B),
        blurRadius: 26,
        offset: Offset(0, 12),
      ),
      BoxShadow(color: Color(0x081E1B4B), blurRadius: 4, offset: Offset(0, 1)),
    ],
    shadowLifted: [
      BoxShadow(
        color: Color(0x1F1E1B4B),
        blurRadius: 40,
        offset: Offset(0, 20),
      ),
      BoxShadow(color: Color(0x0D1E1B4B), blurRadius: 8, offset: Offset(0, 3)),
    ],
  );

  /// Deep navy surfaces that continue the dark hero, with the indigo brand
  /// lifted a step so it stays readable on them.
  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    primaryDeep: Color(0xFF8B93FA),
    primarySoft: Color(0xFF262A60),
    primaryTint: Color(0xFF1B1D42),
    background: Color(0xFF0A0B1C),
    surface: Color(0xFF14162D),
    surfaceAlt: Color(0xFF1B1E39),
    surfaceHigh: Color(0xFF232647),
    border: Color(0xFF262A4A),
    borderStrong: Color(0xFF363B63),
    ink: Color(0xFFEEEFFF),
    inkSoft: Color(0xFFB8BCDD),
    muted: Color(0xFF8288B0),
    hint: Color(0xFF5E6491),
    disabledFill: Color(0xFF262A49),
    disabledInk: Color(0xFF666C96),
    track: Color(0xFF2A2E50),
    safe: Color(0xFF8B93FA),
    dangerSoft: Color(0xFF3A1426),
    errorBorder: Color(0xFF9F1D45),
    shadowSoft: [
      BoxShadow(
        color: Color(0x59000000),
        blurRadius: 26,
        offset: Offset(0, 12),
      ),
      BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
    ],
    shadowLifted: [
      BoxShadow(
        color: Color(0x80000000),
        blurRadius: 40,
        offset: Offset(0, 20),
      ),
      BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3)),
    ],
  );
}

abstract final class AppColors {
  static AppPalette _palette = AppPalette.light;

  /// The palette of the appearance on screen. Set by [AppAppearance].
  static AppPalette get palette => _palette;
  static bool get isDark => _palette.isDark;
  static void usePalette(AppPalette palette) => _palette = palette;

  // Brand ------------------------------------------------------------------
  static const Color primary = Color(0xFF6366F1);

  /// Indigo for text, icons and outlines. Lighter in the dark appearance so it
  /// stays readable on the navy cards.
  static Color get primaryDeep => _palette.primaryDeep;
  static const Color primaryDark = Color(0xFF3730A3);
  static Color get primarySoft => _palette.primarySoft;
  static Color get primaryTint => _palette.primaryTint;
  static const Color violetBright = Color(0xFF8B5CF6);
  static const Color cyan = Color(0xFF0891B2);

  /// Highlight on dark surfaces: icons, rings and links on the hero.
  static const Color spark = Color(0xFF67E8F9);

  /// Second highlight on dark surfaces, paired with [spark] in gradients.
  static const Color lilac = Color(0xFFC4B5FD);
  static const Color pink = Color(0xFFF472B6);
  static const Color gold = Color(0xFFFBBF24);

  // Hero surfaces ----------------------------------------------------------
  static const Color night = Color(0xFF15113D);
  static const Color nightDeep = Color(0xFF07061A);
  static const Color midnight = Color(0xFF0B1224);
  static const Color midnightDeep = Color(0xFF050914);

  /// Text and icons on the dark hero surfaces, in both appearances.
  static const Color onHero = Colors.white;

  // Neutrals ---------------------------------------------------------------
  static Color get background => _palette.background;
  static Color get surface => _palette.surface;
  static Color get surfaceAlt => _palette.surfaceAlt;
  static Color get surfaceHigh => _palette.surfaceHigh;
  static Color get border => _palette.border;
  static Color get borderStrong => _palette.borderStrong;
  static Color get ink => _palette.ink;
  static Color get inkSoft => _palette.inkSoft;
  static Color get muted => _palette.muted;
  static Color get hint => _palette.hint;
  static Color get track => _palette.track;
  static Color get disabledFill => _palette.disabledFill;
  static Color get disabledInk => _palette.disabledInk;

  /// Text in the status colours, lightened in the dark appearance so it stays
  /// readable on the navy cards.
  static Color get dangerText =>
      isDark ? const Color(0xFFFDA4AF) : const Color(0xFFB42318);
  static Color get tealText =>
      isDark ? const Color(0xFF67E8F9) : const Color(0xFF0E7490);
  static Color get successText =>
      isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);

  // Status -----------------------------------------------------------------
  /// "Safe" wears the brand colour, as it did in the original design.
  static Color get safe => _palette.safe;
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFE11D48);
  static Color get dangerSoft => _palette.dangerSoft;

  // Accent families used by the quick actions and stat tiles ----------------
  static const List<Color> iris = [Color(0xFFA5B4FC), Color(0xFF4F46E5)];
  static const List<Color> violet = [Color(0xFFC4B5FD), Color(0xFF7C3AED)];
  static const List<Color> fuchsia = [Color(0xFFF0ABFC), Color(0xFFC026D3)];
  static const List<Color> amber = [Color(0xFFFCD34D), Color(0xFFEA580C)];
  static const List<Color> sky = [Color(0xFF7DD3FC), Color(0xFF2563EB)];
  static const List<Color> rose = [Color(0xFFFDA4AF), Color(0xFFE11D48)];
  static const List<Color> cyanPair = [Color(0xFF67E8F9), Color(0xFF0891B2)];
  static const List<Color> indigo = [Color(0xFFA5B4FC), Color(0xFF4338CA)];
}

/// Gradients used for hero headers, buttons and highlight cards.
abstract final class AppGradients {
  /// Deep indigo night: the student dashboard.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A0920), Color(0xFF1C1650), Color(0xFF3A1D7A)],
    stops: [0.0, 0.55, 1.0],
  );

  /// Near-black base for the full-screen sign-in pages.
  static const LinearGradient night = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF05040F), Color(0xFF0F0C2C), Color(0xFF1B1450)],
    stops: [0.0, 0.5, 1.0],
  );

  /// Obsidian console: the administrator's screens.
  static const LinearGradient admin = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF030712), Color(0xFF0B1530), Color(0xFF14254F)],
    stops: [0.0, 0.55, 1.0],
  );

  /// Primary action: buttons, the add button and active indicators.
  static const LinearGradient primary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F46E5), Color(0xFF7C3AED), Color(0xFFA855F7)],
  );

  /// Highlight cards inside a page, for example the report total.
  static const LinearGradient card = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF241F6B), Color(0xFF4F46E5), Color(0xFF8B5CF6)],
    stops: [0.0, 0.55, 1.0],
  );

  /// The card surface of the dark appearance: a navy pane lit slightly from
  /// the top-left, so cards read as glass instead of flat boxes.
  static const LinearGradient glassSurface = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1C1F40), Color(0xFF14162D), Color(0xFF111329)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient danger = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFB7185), Color(0xFFBE123C)],
  );

  /// A two-colour accent pair as a diagonal gradient.
  static LinearGradient pair(List<Color> colors) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: colors,
  );
}

/// Soft, indigo-tinted shadows. Pure grey shadows look dirty on the cool
/// background.
abstract final class AppShadows {
  static List<BoxShadow> get soft => AppColors.palette.shadowSoft;

  static List<BoxShadow> get lifted => AppColors.palette.shadowLifted;

  /// Coloured glow under a gradient button or icon tile.
  static List<BoxShadow> glow(Color color, {double strength = 0.38}) => [
    BoxShadow(
      color: color.withValues(alpha: strength),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];
}

/// Corner radii, so every card on every screen has the same curve.
abstract final class AppRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;
  static const double hero = 34;
}

/// The family name declared in `pubspec.yaml`.
const String kAppFontFamily = 'PlusJakartaSans';

/// The card surface with the soft shadow and hairline border used on every
/// screen. [color], [borderColor] and [shadow] default to the active palette;
/// [showBorder] false draws no border. Without a [color], the dark appearance
/// draws the card as a lit glass pane ([AppGradients.glassSurface]).
BoxDecoration appCardDecoration({
  double radius = AppRadii.lg,
  Color? color,
  Color? borderColor,
  bool showBorder = true,
  List<BoxShadow>? shadow,
}) {
  final glass = color == null && AppColors.isDark;
  return BoxDecoration(
    color: glass ? null : color ?? AppColors.surface,
    gradient: glass ? AppGradients.glassSurface : null,
    borderRadius: BorderRadius.circular(radius),
    border: showBorder
        ? Border.all(color: borderColor ?? AppColors.border)
        : null,
    boxShadow: shadow ?? AppShadows.soft,
  );
}

/// Builds the application theme.
abstract final class AppTheme {
  static ThemeData light() => build(AppPalette.light);

  static ThemeData dark() => build(AppPalette.dark);

  static ThemeData build(AppPalette p) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: p.brightness,
        ).copyWith(
          primary: AppColors.primary,
          onPrimary: Colors.white,
          primaryContainer: p.primarySoft,
          onPrimaryContainer: p.isDark ? p.ink : AppColors.primaryDark,
          secondary: AppColors.cyan,
          onSecondary: Colors.white,
          secondaryContainer: p.isDark
              ? const Color(0xFF103A48)
              : const Color(0xFFE0F7FB),
          onSecondaryContainer: p.isDark
              ? const Color(0xFFA5F3FC)
              : const Color(0xFF164E63),
          tertiary: const Color(0xFF6D28D9),
          error: AppColors.danger,
          onError: Colors.white,
          surface: p.background,
          onSurface: p.ink,
          onSurfaceVariant: p.inkSoft,
          surfaceContainerLowest: p.surface,
          surfaceContainerLow: p.surface,
          surfaceContainer: p.surface,
          surfaceContainerHigh: p.surfaceAlt,
          surfaceContainerHighest: p.surfaceHigh,
          outline: p.borderStrong,
          outlineVariant: p.border,
          surfaceTint: Colors.transparent,
        );

    final textTheme = _textTheme(p);

    OutlineInputBorder inputBorder(Color color, {double width = 1.2}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    final roundedButton = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
    );
    const buttonText = TextStyle(
      fontFamily: kAppFontFamily,
      fontSize: 15,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      fontFamily: kAppFontFamily,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(
            backgroundColor: p.background,
          ),
          TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(
            backgroundColor: p.background,
          ),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(
            backgroundColor: p.background,
          ),
        },
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: p.background,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: p.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        toolbarHeight: 64,
        iconTheme: IconThemeData(color: p.ink, size: 24),
        actionsIconTheme: IconThemeData(color: p.ink, size: 24),
        titleTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: p.ink,
          letterSpacing: -0.4,
        ),
      ),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) =>
            const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: p.surface,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 17,
        ),
        border: inputBorder(p.border),
        enabledBorder: inputBorder(p.border),
        disabledBorder: inputBorder(p.border),
        focusedBorder: inputBorder(AppColors.primary, width: 2),
        errorBorder: inputBorder(p.errorBorder),
        focusedErrorBorder: inputBorder(AppColors.danger, width: 2),
        prefixIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? AppColors.primary
              : p.muted,
        ),
        suffixIconColor: p.muted,
        labelStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.error)
                ? AppColors.danger
                : p.primaryDeep,
            fontWeight: FontWeight.w700,
          ),
        ),
        hintStyle: TextStyle(color: p.hint, fontWeight: FontWeight.w500),
        helperStyle: TextStyle(color: p.muted, fontSize: 12),
        errorStyle: const TextStyle(
          color: AppColors.danger,
          fontWeight: FontWeight.w600,
        ),
        prefixStyle: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w700),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.disabledFill,
          disabledForegroundColor: p.disabledInk,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: roundedButton,
          textStyle: buttonText,
          elevation: 0,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: p.disabledFill,
          disabledForegroundColor: p.disabledInk,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: roundedButton,
          textStyle: buttonText,
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.primaryDeep,
          backgroundColor: p.surface,
          disabledForegroundColor: p.disabledInk,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          side: BorderSide(color: p.borderStrong, width: 1.3),
          shape: roundedButton,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primaryDeep,
          textStyle: buttonText.copyWith(fontSize: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: p.inkSoft),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 6,
        focusElevation: 6,
        hoverElevation: 8,
        highlightElevation: 10,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        extendedTextStyle: buttonText,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 22),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: p.surface,
          foregroundColor: p.inkSoft,
          selectedBackgroundColor: AppColors.primary,
          selectedForegroundColor: Colors.white,
          side: BorderSide(color: p.border, width: 1.2),
          minimumSize: const Size(0, 48),
          textStyle: buttonText.copyWith(fontSize: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.primarySoft,
        disabledColor: p.surfaceAlt,
        side: BorderSide(color: p.border, width: 1.2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm + 2),
        ),
        labelStyle: TextStyle(
          fontFamily: kAppFontFamily,
          color: p.ink,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        iconTheme: IconThemeData(color: p.primaryDeep, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        checkmarkColor: p.primaryDeep,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.isDark ? p.surfaceHigh : p.ink,
        elevation: 8,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        contentTextStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 14,
          height: 1.35,
        ),
        actionTextColor: AppColors.spark,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
        titleTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: p.ink,
          letterSpacing: -0.3,
        ),
        contentTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 14.5,
          height: 1.45,
          color: p.inkSoft,
          fontWeight: FontWeight.w500,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: p.borderStrong,
        dragHandleSize: const Size(44, 5),
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x331E1B4B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        textStyle: TextStyle(
          fontFamily: kAppFontFamily,
          color: p.ink,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.primaryDeep,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
        titleTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 12.5,
          height: 1.4,
          fontWeight: FontWeight.w500,
          color: p.muted,
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: p.primarySoft,
        circularTrackColor: Colors.transparent,
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Color(0xFFFF4D4F),
        textColor: Colors.white,
        textStyle: TextStyle(
          fontFamily: kAppFontFamily,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: (p.isDark ? p.surfaceHigh : p.ink).withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(
          fontFamily: kAppFontFamily,
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.night,
        headerForegroundColor: Colors.white,
        rangePickerBackgroundColor: p.surface,
        rangePickerHeaderBackgroundColor: AppColors.night,
        rangePickerHeaderForegroundColor: Colors.white,
        rangeSelectionBackgroundColor: p.primarySoft,
        todayBorder: const BorderSide(color: AppColors.primary, width: 1.4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : p.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : p.track,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: p.borderStrong, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : Colors.transparent,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: AppColors.primary.withValues(alpha: 0.25),
        selectionHandleColor: AppColors.primary,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.primarySoft,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: kAppFontFamily,
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? p.primaryDeep
                : p.muted,
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(p.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(8),
        thumbColor: WidgetStatePropertyAll(
          AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
    );
  }

  static TextTheme _textTheme(AppPalette p) {
    final base = TextStyle(
      fontFamily: kAppFontFamily,
      color: p.ink,
      fontWeight: FontWeight.w500,
    );

    return TextTheme(
      displayLarge: base.copyWith(
        fontSize: 52,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.6,
      ),
      displayMedium: base.copyWith(
        fontSize: 42,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.2,
      ),
      displaySmall: base.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w800,
        letterSpacing: -1,
      ),
      headlineLarge: base.copyWith(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineMedium: base.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
      ),
      headlineSmall: base.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
      titleLarge: base.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      titleMedium: base.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
      ),
      titleSmall: base.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
      bodyLarge: base.copyWith(fontSize: 16, height: 1.45),
      bodyMedium: base.copyWith(fontSize: 14, height: 1.45),
      bodySmall: base.copyWith(fontSize: 12.5, height: 1.4, color: p.muted),
      labelLarge: base.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      labelMedium: base.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700),
      labelSmall: base.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    );
  }
}
