import 'package:flutter/material.dart';

/// One complete set of colours. [AppColors] reads from the active one.
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.card,
    required this.cardHigh,
    required this.emerald,
    required this.gold,
    required this.text,
    required this.textMuted,
    required this.light,
    required this.error,
    required this.outline,
    required this.onGold,
  });
  final Brightness brightness;
  final Color background, surface, card, cardHigh, emerald, gold, text;
  final Color textMuted, light, error, outline, onGold;

  static const dark = AppPalette(
    brightness: Brightness.dark,
    background: Color(0xFF111A18),
    surface: Color(0xFF1C2923),
    card: Color(0xFF26352D),
    cardHigh: Color(0xFF2F4137),
    emerald: Color(0xFF43B581),
    gold: Color(0xFFE6B85C),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xFFA9B7AD),
    light: Color(0xFFF2EBDD),
    error: Color(0xFFD95D52),
    outline: Color(0x1FFFFFFF),
    onGold: Color(0xFF1B1608),
  );

  /// Warm parchment variant. Accents are darkened so text on the light
  /// background keeps at least 4.5:1 contrast.
  static const lightMode = AppPalette(
    brightness: Brightness.light,
    background: Color(0xFFF2EBDD),
    surface: Color(0xFFFAF6EE),
    card: Color(0xFFFFFDF8),
    cardHigh: Color(0xFFE8DECB),
    emerald: Color(0xFF237A52),
    gold: Color(0xFF9A6A14),
    text: Color(0xFF17211D),
    textMuted: Color(0xFF55655B),
    light: Color(0xFFFFFDF8),
    error: Color(0xFFB8433A),
    outline: Color(0x26000000),
    onGold: Color(0xFFFFFFFF),
  );
}

/// Design tokens shared by the app shell and every game.
/// Games must read colours from here, never hard-code hex values.
/// The values follow the theme chosen in Settings; the app rebuilds every
/// screen when it changes.
abstract final class AppColors {
  static AppPalette palette = AppPalette.dark;

  static bool get isDark => palette.brightness == Brightness.dark;
  static Color get background => palette.background;
  static Color get surface => palette.surface;
  static Color get card => palette.card;
  static Color get cardHigh => palette.cardHigh;
  static Color get emerald => palette.emerald;
  static Color get gold => palette.gold;
  static Color get text => palette.text;
  static Color get textMuted => palette.textMuted;
  static Color get light => palette.light;
  static Color get success => palette.emerald;
  static Color get error => palette.error;
  static Color get outline => palette.outline;
  static Color get onGold => palette.onGold;
}

abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class Radii {
  static const sm = 10.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const pill = 999.0;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 160);
  static const normal = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 420);
  static const curve = Curves.easeOutCubic;
}

/// Minimum touch target (Apple HIG 44pt / Material 48dp).
const double kMinTouch = 48;

ThemeData buildAppTheme() {
  final scheme = ColorScheme(
    brightness: AppColors.palette.brightness,
    onSecondaryContainer: AppColors.text,
    onError: Colors.white,
    surface: AppColors.surface,
    primary: AppColors.emerald,
    onPrimary: AppColors.background,
    secondary: AppColors.gold,
    onSecondary: AppColors.onGold,
    error: AppColors.error,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.textMuted,
    outline: AppColors.outline,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: AppColors.palette.brightness,
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: InkSparkle.splashFactory,
  );
  final text = base.textTheme.apply(
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
  );
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: text.bodyMedium?.copyWith(color: AppColors.textMuted),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.emerald.withValues(alpha: 0.18),
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? AppColors.emerald
              : AppColors.textMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected)
              ? AppColors.text
              : AppColors.textMuted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.emerald.withValues(alpha: 0.18),
      selectedIconTheme: IconThemeData(color: AppColors.emerald),
      unselectedIconTheme: IconThemeData(color: AppColors.textMuted),
      selectedLabelTextStyle: TextStyle(
        color: AppColors.text,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: AppColors.textMuted,
        fontSize: 12,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.onGold,
        minimumSize: const Size(kMinTouch * 2, kMinTouch),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(kMinTouch * 2, kMinTouch),
        side: BorderSide(color: AppColors.outline, width: 1.2),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Colors.white
            : AppColors.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.emerald
            : AppColors.card,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.gold
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.onGold
              : AppColors.text,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: AppColors.outline)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.cardHigh,
      contentTextStyle: TextStyle(color: AppColors.text),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
