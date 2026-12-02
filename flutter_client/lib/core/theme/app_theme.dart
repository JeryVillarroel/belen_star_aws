import 'package:flutter/material.dart';

import '../layout/motion.dart';
import 'app_tokens.dart';
import 'brand_colors.dart';
import 'neutral_scale.dart';

/// Motion helper honoring reduced motion (Req 3.9).
abstract final class AppMotion {
  static const Duration themeSwitch = Duration(milliseconds: 250);
  static const Duration transition = Duration(milliseconds: 300);

  /// True when the browser reports `prefers-reduced-motion`.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Returns [base], or [Duration.zero] when animations are disabled.
  static Duration duration(
    BuildContext context, [
    Duration base = themeSwitch,
  ]) => reduced(context) ? Duration.zero : base;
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

  /// Hover/focus overlay animation, at most 150 ms (Req 5.x).
  static const Duration overlayDuration = Duration(milliseconds: 150);

  static ThemeData _build(ColorScheme scheme, Color background) {
    final b = scheme.brightness;
    final dark = b == Brightness.dark;
    final tokens = dark ? AppTokens.dark() : AppTokens.light();
    final surface = dark ? BrandColors.darkSurface : BrandColors.lightSurface;
    final onSurface = scheme.onSurface;
    final secondaryText = NeutralScale.secondaryText(b);
    final border = tokens.hairlineBorder;
    final ring = tokens.focusRing;
    final controlBorder = tokens.controlBorder;
    final indicator = scheme.primary.withValues(alpha: dark ? 0.20 : 0.10);
    final hover = tokens.hoverOverlay;
    final focusOverlay = tokens.hoverOverlay;
    final pressed = scheme.primary.withValues(alpha: 0.12);
    // Primary as text/icon color: nudged (derived tone only, never
    // BrandColors) to 4.5:1 on the nav indicator, surface and background.
    final accent = ensureContrast(
      ensureContrast(
        ensureContrast(scheme.primary, Color.alphaBlend(indicator, surface)),
        surface,
      ),
      background,
    );

    const shape = RoundedRectangleBorder(borderRadius: AppTokens.radius8);
    final ringSide = BorderSide(color: ring, width: 2);

    WidgetStateProperty<Color?> overlay() =>
        WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.pressed)) return pressed;
          if (s.contains(WidgetState.focused)) return focusOverlay;
          if (s.contains(WidgetState.hovered)) return hover;
          return null;
        });

    WidgetStateProperty<BorderSide?> sideWithRing(BorderSide? normal) =>
        WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.focused)) return ringSide;
          return normal;
        });

    ButtonStyle buttonStyle({Color? bg, Color? fg, BorderSide? side}) =>
        ButtonStyle(
          // Disabled actions use the Material 3 disabled tones of the
          // scheme, so they never look like the enabled action.
          backgroundColor: bg == null
              ? null
              : WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.disabled)
                      ? scheme.onSurface.withValues(alpha: 0.12)
                      : bg,
                ),
          foregroundColor: fg == null
              ? null
              : WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.disabled)
                      ? scheme.onSurface.withValues(alpha: 0.38)
                      : fg,
                ),
          overlayColor: overlay(),
          side: sideWithRing(side),
          shape: const WidgetStatePropertyAll(shape),
          minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
          animationDuration: overlayDuration,
        );

    // Navigation colors come from the nav* tokens (Req 20.3 to 20.7): dark
    // green with light foregrounds in the light theme, unchanged in dark.
    final navIndicator = tokens.navIndicator;
    final selectedLabel = TextStyle(
      color: tokens.onNavSelected,
      fontWeight: FontWeight.w600,
      fontSize: 12,
    );
    final unselectedLabel = TextStyle(
      color: tokens.onNavSurfaceMuted,
      fontSize: 12,
    );
    final selectedIcon = IconThemeData(color: tokens.onNavSelected);
    final unselectedIcon = IconThemeData(color: tokens.onNavSurfaceMuted);
    final navOverlay = WidgetStateProperty.resolveWith<Color?>((s) {
      if (s.contains(WidgetState.pressed) ||
          s.contains(WidgetState.focused) ||
          s.contains(WidgetState.hovered)) {
        return tokens.navHoverOverlay;
      }
      return null;
    });

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      extensions: <ThemeExtension<dynamic>>[tokens],
      focusColor: focusOverlay,
      hoverColor: hover,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitionsBuilder(),
          TargetPlatform.iOS: AppPageTransitionsBuilder(),
          TargetPlatform.macOS: AppPageTransitionsBuilder(),
          TargetPlatform.windows: AppPageTransitionsBuilder(),
          TargetPlatform.linux: AppPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.navSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: navIndicator,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? selectedIcon : unselectedIcon,
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? selectedLabel
              : unselectedLabel,
        ),
        overlayColor: navOverlay,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: tokens.navSurface,
        indicatorColor: navIndicator,
        selectedIconTheme: selectedIcon,
        unselectedIconTheme: unselectedIcon,
        selectedLabelTextStyle: selectedLabel,
        unselectedLabelTextStyle: unselectedLabel,
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: tokens.navSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: navIndicator,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? selectedIcon : unselectedIcon,
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? selectedLabel.copyWith(fontSize: 14)
              : unselectedLabel.copyWith(fontSize: 14),
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppTokens.radius12,
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppTokens.space16,
          vertical: AppTokens.space12,
        ),
        labelStyle: TextStyle(color: secondaryText),
        hintStyle: TextStyle(color: secondaryText),
        border: OutlineInputBorder(
          borderRadius: AppTokens.radius8,
          borderSide: BorderSide(color: controlBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppTokens.radius8,
          borderSide: BorderSide(color: controlBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppTokens.radius8,
          borderSide: ringSide,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppTokens.radius8,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppTokens.radius8,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: indicator,
        labelStyle: TextStyle(color: onSurface),
        side: BorderSide(color: controlBorder),
        shape: const RoundedRectangleBorder(borderRadius: AppTokens.radius8),
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppTokens.radius16,
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          side: BorderSide(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? BrandColors.darkText : BrandColors.lightText,
        contentTextStyle: TextStyle(
          color: dark ? BrandColors.deepNightBlue : BrandColors.lightSurface,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppTokens.radius8),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? BrandColors.darkText : BrandColors.lightText,
          borderRadius: AppTokens.radius6,
        ),
        textStyle: TextStyle(
          color: dark ? BrandColors.deepNightBlue : BrandColors.lightSurface,
          fontSize: 12,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: NeutralScale.divider(b),
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: secondaryText,
        textColor: onSurface,
        selectedColor: accent,
        selectedTileColor: indicator,
        shape: const RoundedRectangleBorder(borderRadius: AppTokens.radius8),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: buttonStyle(bg: scheme.secondary, fg: scheme.onSecondary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: buttonStyle(bg: scheme.secondary, fg: scheme.onSecondary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: buttonStyle(
          fg: accent,
          side: BorderSide(color: controlBorder),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: buttonStyle(fg: accent)),
    );
  }
}
