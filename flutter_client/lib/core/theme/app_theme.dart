import 'package:flutter/material.dart';

import 'brand_colors.dart';

/// Motion helper honoring reduced motion (Req 3.9).
abstract final class AppMotion {
  static const Duration themeSwitch = Duration(milliseconds: 250);
  static const Duration transition = Duration(milliseconds: 300);

  /// True when the browser reports `prefers-reduced-motion`.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Returns [base], or [Duration.zero] when animations are disabled.
  static Duration duration(BuildContext context, [Duration base = themeSwitch]) =>
      reduced(context) ? Duration.zero : base;
}

abstract final class AppTheme {
  static const String lightLogoAsset = 'assets/logo/LogoBelenStar_ligth.jpeg';
  static const String darkLogoAsset = 'assets/logo/LogoBelenStar_dark.jpeg';

  /// Logo for the effective brightness (Req 2.2, 2.3).
  static String logoAsset(Brightness brightness) =>
      brightness == Brightness.dark ? darkLogoAsset : lightLogoAsset;

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: BrandColors.forestGreen,
      onPrimary: Colors.white,
      secondary: BrandColors.warmOrange,
      onSecondary: BrandColors.lightText,
      error: Color(0xFFB3261E),
      onError: Colors.white,
      surface: BrandColors.lightBackground,
      onSurface: BrandColors.lightText,
      surfaceContainerHighest: BrandColors.lightSurface,
    );
    return _build(scheme, BrandColors.lightBackground);
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: BrandColors.illuminatedGreen,
      onPrimary: Colors.white,
      secondary: BrandColors.brightOrange,
      onSecondary: BrandColors.deepNightBlue,
      tertiary: BrandColors.brightGoldenYellow,
      onTertiary: BrandColors.deepNightBlue,
      tertiaryContainer: BrandColors.softLightBeam,
      onTertiaryContainer: BrandColors.deepNightBlue,
      secondaryContainer: BrandColors.goldenAmber,
      onSecondaryContainer: BrandColors.deepNightBlue,
      primaryContainer: BrandColors.cream,
      onPrimaryContainer: BrandColors.deepNightBlue,
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      surface: BrandColors.deepNightBlue,
      onSurface: BrandColors.darkText,
      surfaceContainerHighest: BrandColors.darkSurface,
    );
    return _build(scheme, BrandColors.deepNightBlue);
  }

  static ThemeData _build(ColorScheme scheme, Color background) => ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: background,
        canvasColor: background,
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.brightness == Brightness.dark
              ? BrandColors.darkSurface
              : scheme.primary,
          foregroundColor:
              scheme.brightness == Brightness.dark ? scheme.onSurface : scheme.onPrimary,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.secondary,
            foregroundColor: scheme.onSecondary,
          ),
        ),
      );
}
