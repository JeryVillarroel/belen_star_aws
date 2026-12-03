import 'package:flutter/material.dart';

import '../models/case_models.dart' show CaseStatus;
import 'brand_colors.dart';
import 'neutral_scale.dart';

/// Design tokens: spacing, radius, border, typography and elevation.
///
/// Attached to `ThemeData.extensions`; read with
/// `Theme.of(context).extension<AppTokens>()!`.
///
/// Adding a field: add it to the constructor, [_build], [copyWith] and
/// [lerp]. Both [AppTokens.light] and [AppTokens.dark] go through [_build],
/// so a new required parameter cannot be set in one theme and missed in
/// the other.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.hairlineBorder,
    required this.display,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.label,
    required this.caption,
    required this.elevation1,
    required this.elevation2,
    required this.focusRing,
    required this.hoverOverlay,
    required this.controlBorder,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.photoBorder,
    required this.photoPlaceholderBackground,
    required this.photoPlaceholderForeground,
    required this.mapOverlaySurface,
    required this.onMapOverlay,
    required this.mapOverlayBorder,
    required this.status,
    required this.matchAccent,
    required this.sightingMarkerFill,
    required this.markerInk,
    required this.markerShadow,
    required this.markerBadgeBorder,
    required this.pathLine,
    required this.tilesErrorSurface,
    required this.onTilesError,
    required this.navSurface,
    required this.onNavSurface,
    required this.onNavSurfaceMuted,
    required this.onNavSelected,
    required this.navDivider,
    required this.navIndicator,
    required this.navIndicatorBar,
    required this.navHoverOverlay,
    required this.navGroupLabel,
    this.navLogoPlate,
  });

  /// Spacing scale values in logical pixels.
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;
  static const double space48 = 48;
  static const double space64 = 64;

  /// The full spacing scale, ascending.
  static const List<double> spacingScale = [
    space4,
    space8,
    space12,
    space16,
    space24,
    space32,
    space48,
    space64,
  ];

  /// Radius scale.
  static const BorderRadius radius6 = BorderRadius.all(Radius.circular(6));
  static const BorderRadius radius8 = BorderRadius.all(Radius.circular(8));
  static const BorderRadius radius12 = BorderRadius.all(Radius.circular(12));
  static const BorderRadius radius16 = BorderRadius.all(Radius.circular(16));

  /// Padding helpers. Directional so they mirror in RTL.
  static const EdgeInsetsDirectional padding4 = EdgeInsetsDirectional.all(4);
  static const EdgeInsetsDirectional padding8 = EdgeInsetsDirectional.all(8);
  static const EdgeInsetsDirectional padding12 = EdgeInsetsDirectional.all(12);
  static const EdgeInsetsDirectional padding16 = EdgeInsetsDirectional.all(16);
  static const EdgeInsetsDirectional padding24 = EdgeInsetsDirectional.all(24);
  static const EdgeInsetsDirectional padding32 = EdgeInsetsDirectional.all(32);
  static const EdgeInsetsDirectional padding48 = EdgeInsetsDirectional.all(48);
  static const EdgeInsetsDirectional padding64 = EdgeInsetsDirectional.all(64);

  /// Horizontal-only directional padding for [value].
  static EdgeInsetsDirectional horizontal(double value) =>
      EdgeInsetsDirectional.symmetric(horizontal: value);

  /// Vertical-only directional padding for [value].
  static EdgeInsetsDirectional vertical(double value) =>
      EdgeInsetsDirectional.symmetric(vertical: value);

  /// Maximum shadow opacity (12%).
  static const double maxShadowOpacity = 0.12;

  /// Sans-serif family shared by every text style.
  static const String fontFamily = 'Roboto';
  static const List<String> fontFamilyFallback = [
    'Segoe UI',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  /// 1 px border color for the active brightness.
  final Color hairlineBorder;

  final TextStyle display;
  final TextStyle title;
  final TextStyle subtitle;
  final TextStyle body;
  final TextStyle label;
  final TextStyle caption;

  final List<BoxShadow> elevation1;
  final List<BoxShadow> elevation2;

  /// Keyboard focus ring, at least 3:1 on the surface.
  final Color focusRing;

  /// Translucent hover/focus overlay.
  final Color hoverOverlay;

  /// Interactive control border, at least 3:1 on the surface.
  final Color controlBorder;

  /// Decorative shimmer tones (about 1.5:1 between each other and the surface).
  final Color skeletonBase;
  final Color skeletonHighlight;

  final Color photoBorder;
  final Color photoPlaceholderBackground;
  final Color photoPlaceholderForeground;

  /// Surface, text and border of controls drawn over a map.
  final Color mapOverlaySurface;
  final Color onMapOverlay;
  final Color mapOverlayBorder;

  /// Badge colors per case status.
  final StatusColors status;

  /// Accent for a likely-match sighting (border and icon).
  final Color matchAccent;

  /// Fill of every sighting marker (Bright Golden Yellow in both themes).
  final Color sightingMarkerFill;

  /// Outline and order number on [sightingMarkerFill], at least 4.5:1.
  final Color markerInk;

  /// Drop shadow of the last-seen pin.
  final Color markerShadow;

  /// Thin ring around the likely-match badge.
  final Color markerBadgeBorder;

  /// Path polyline between sightings, at least 3:1 on [mapOverlaySurface].
  final Color pathLine;

  /// Tile-error banner surface and its text/icon color (at least 4.5:1).
  final Color tilesErrorSurface;
  final Color onTilesError;

  /// Navigation surface (side menu, rail, bottom bar). Dark green in the light
  /// theme, darkSurface in the dark theme (Req 20.3, 20.7).
  final Color navSurface;

  /// Labels, icons, switches and sign-out on [navSurface], at least 4.5:1.
  final Color onNavSurface;

  /// Unselected entries and group label on [navSurface], at least 4.5:1.
  final Color onNavSurfaceMuted;

  /// Selected icon and label, at least 4.5:1 on the blended [navIndicator].
  final Color onNavSelected;

  /// Edge and group divider on [navSurface], at least 3:1 (light) .
  final Color navDivider;

  /// Translucent tint behind the active entry.
  final Color navIndicator;

  /// 3 px leading bar of the active entry, at least 3:1 on [navSurface].
  final Color navIndicatorBar;

  /// Hover and focus overlay on [navSurface].
  final Color navHoverOverlay;

  /// Group label (e.g. Information) in the expanded side menu: white in the
  /// light theme, the ambient onSurfaceVariant (= [text]) in the dark theme.
  final Color navGroupLabel;

  /// Light plate behind the logo on [navSurface]; null when not needed.
  final Color? navLogoPlate;

  /// Light-theme tokens.
  factory AppTokens.light() => _build(
    brightness: Brightness.light,
    text: BrandColors.lightText,
    shadow: BrandColors.lightText,
    surface: BrandColors.lightSurface,
    background: BrandColors.lightBackground,
    focusRing: BrandColors.forestGreen,
    hoverBase: BrandColors.forestGreen,
    matchAccent: BrandColors.warmOrange,
    primary: BrandColors.forestGreen,
    mapOverlaySurface: BrandColors.lightSurface,
    errorAccent: const Color(0xFFB3261E),
    accents: const {
      CaseStatus.activo: BrandColors.warmOrange,
      CaseStatus.enInvestigacion: BrandColors.goldenAmber,
      CaseStatus.encontrado: BrandColors.forestGreen,
      CaseStatus.cerrado: BrandColors.lightText,
    },
  );

  /// Dark-theme tokens.
  factory AppTokens.dark() => _build(
    brightness: Brightness.dark,
    text: BrandColors.darkText,
    shadow: const Color(0xFF000000),
    surface: BrandColors.darkSurface,
    background: BrandColors.deepNightBlue,
    focusRing:
        contrastRatio(BrandColors.goldenAmber, BrandColors.darkSurface) >= 3
        ? BrandColors.goldenAmber
        : BrandColors.brightGoldenYellow,
    hoverBase: BrandColors.illuminatedGreen,
    matchAccent: BrandColors.brightOrange,
    primary: BrandColors.illuminatedGreen,
    mapOverlaySurface: BrandColors.darkSurface,
    errorAccent: const Color(0xFFF2B8B5),
    accents: const {
      CaseStatus.activo: BrandColors.brightOrange,
      CaseStatus.enInvestigacion: BrandColors.brightGoldenYellow,
      CaseStatus.encontrado: BrandColors.illuminatedGreen,
      CaseStatus.cerrado: BrandColors.darkText,
    },
  );

  static AppTokens _build({
    required Brightness brightness,
    required Color text,
    required Color shadow,
    required Color surface,
    required Color background,
    required Color focusRing,
    required Color hoverBase,
    required Color matchAccent,
    required Color primary,
    required Color mapOverlaySurface,
    required Color errorAccent,
    required Map<CaseStatus, Color> accents,
  }) {
    final hairline = NeutralScale.border(brightness);
    final dark = brightness == Brightness.dark;
    final skeletonHighlight = ensureContrast(
      Color.lerp(surface, text, 0.10)!,
      surface,
      min: 1.5,
    );
    // Starting from the same tone nudges it away from the highlight.
    final skeletonBase = ensureContrast(
      skeletonHighlight,
      skeletonHighlight,
      min: 1.5,
    );
    final photoPlaceholderBackground = Color.lerp(surface, text, 0.06)!;
    final secondaryText = NeutralScale.secondaryText(brightness);
    const markerFill = BrandColors.brightGoldenYellow;
    final tilesErrorSurface = Color.lerp(mapOverlaySurface, errorAccent, 0.14)!;
    final statusStyles = <CaseStatus, StatusStyle>{
      for (final e in accents.entries)
        e.key: StatusStyle.fromAccent(e.value, surface),
    };
    TextStyle style(
      double size,
      FontWeight weight,
      double height, {
      Color? color,
    }) => TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color ?? text,
    );

    // Navigation surface (Req 20.3 to 20.7). Dark values equal the previous
    // theme values; light uses forestGreen as is, with light foregrounds.
    final Color navSurface;
    final Color onNavSurface;
    final Color onNavSurfaceMuted;
    final Color onNavSelected;
    final Color navDivider;
    final Color navIndicator;
    final Color navIndicatorBar;
    final Color navHoverOverlay;
    final Color navGroupLabel;
    final Color? navLogoPlate;
    if (dark) {
      navSurface = surface;
      onNavSurface = text;
      onNavSurfaceMuted = secondaryText;
      navIndicator = primary.withValues(alpha: 0.20);
      onNavSelected = ensureContrast(
        ensureContrast(
          ensureContrast(primary, Color.alphaBlend(navIndicator, surface)),
          surface,
        ),
        background,
      );
      navDivider = hairline;
      navIndicatorBar = primary;
      navHoverOverlay = hoverBase.withValues(alpha: 0.08);
      navGroupLabel = text;
      navLogoPlate = null;
    } else {
      navSurface = BrandColors.forestGreen;
      onNavSurface = ensureContrast(BrandColors.cream, navSurface);
      onNavSurfaceMuted = ensureContrast(
        Color.lerp(navSurface, onNavSurface, 0.8)!,
        navSurface,
      );
      onNavSelected = onNavSurface;
      navIndicator = onNavSurface.withValues(alpha: 0.16);
      navDivider = ensureContrast(
        Color.lerp(navSurface, onNavSurface, 0.4)!,
        navSurface,
        min: 3,
      );
      navIndicatorBar = BrandColors.goldenAmber;
      navHoverOverlay = onNavSurface.withValues(alpha: 0.12);
      navGroupLabel = Colors.white;
      navLogoPlate = BrandColors.lightSurface;
    }

    return AppTokens(
      hairlineBorder: hairline,
      display: style(32, FontWeight.w600, 1.25),
      title: style(22, FontWeight.w600, 1.3),
      subtitle: style(16, FontWeight.w500, 1.4),
      body: style(14, FontWeight.w400, 1.5),
      label: style(13, FontWeight.w500, 1.3),
      caption: style(
        12,
        FontWeight.w400,
        1.4,
        color: NeutralScale.secondaryText(brightness),
      ),
      elevation1: [
        BoxShadow(
          color: shadow.withValues(alpha: 0.06),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ],
      elevation2: [
        BoxShadow(
          color: shadow.withValues(alpha: maxShadowOpacity),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
      focusRing: ensureContrast(focusRing, surface, min: 3),
      hoverOverlay: hoverBase.withValues(alpha: 0.08),
      controlBorder: ensureContrast(
        Color.lerp(surface, text, 0.5)!,
        surface,
        min: 3,
      ),
      skeletonBase: skeletonBase,
      skeletonHighlight: skeletonHighlight,
      photoBorder: ensureContrast(
        dark ? Color.lerp(surface, text, 0.24)! : hairline,
        background,
        min: 3,
      ),
      photoPlaceholderBackground: photoPlaceholderBackground,
      photoPlaceholderForeground: ensureContrast(
        secondaryText,
        photoPlaceholderBackground,
      ),
      mapOverlaySurface: mapOverlaySurface,
      onMapOverlay: ensureContrast(text, mapOverlaySurface),
      mapOverlayBorder: ensureContrast(
        Color.lerp(mapOverlaySurface, text, 0.5)!,
        background,
        min: 3,
      ),
      status: StatusColors(statusStyles),
      matchAccent: matchAccent,
      sightingMarkerFill: markerFill,
      markerInk: ensureContrast(BrandColors.lightText, markerFill),
      markerShadow: shadow.withValues(alpha: 0.54),
      markerBadgeBorder: mapOverlaySurface,
      pathLine: ensureContrast(matchAccent, mapOverlaySurface, min: 3),
      tilesErrorSurface: tilesErrorSurface,
      onTilesError: ensureContrast(errorAccent, tilesErrorSurface),
      navSurface: navSurface,
      onNavSurface: onNavSurface,
      onNavSurfaceMuted: onNavSurfaceMuted,
      onNavSelected: onNavSelected,
      navDivider: navDivider,
      navIndicator: navIndicator,
      navIndicatorBar: navIndicatorBar,
      navHoverOverlay: navHoverOverlay,
      navGroupLabel: navGroupLabel,
      navLogoPlate: navLogoPlate,
    );
  }

  @override
  AppTokens copyWith({
    Color? hairlineBorder,
    TextStyle? display,
    TextStyle? title,
    TextStyle? subtitle,
    TextStyle? body,
    TextStyle? label,
    TextStyle? caption,
    List<BoxShadow>? elevation1,
    List<BoxShadow>? elevation2,
    Color? focusRing,
    Color? hoverOverlay,
    Color? controlBorder,
    Color? skeletonBase,
    Color? skeletonHighlight,
    Color? photoBorder,
    Color? photoPlaceholderBackground,
    Color? photoPlaceholderForeground,
    Color? mapOverlaySurface,
    Color? onMapOverlay,
    Color? mapOverlayBorder,
    StatusColors? status,
    Color? matchAccent,
    Color? sightingMarkerFill,
    Color? markerInk,
    Color? markerShadow,
    Color? markerBadgeBorder,
    Color? pathLine,
    Color? tilesErrorSurface,
    Color? onTilesError,
    Color? navSurface,
    Color? onNavSurface,
    Color? onNavSurfaceMuted,
    Color? onNavSelected,
    Color? navDivider,
    Color? navIndicator,
    Color? navIndicatorBar,
    Color? navHoverOverlay,
    Color? navGroupLabel,
    Color? navLogoPlate,
  }) {
    return AppTokens(
      hairlineBorder: hairlineBorder ?? this.hairlineBorder,
      display: display ?? this.display,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      body: body ?? this.body,
      label: label ?? this.label,
      caption: caption ?? this.caption,
      elevation1: elevation1 ?? this.elevation1,
      elevation2: elevation2 ?? this.elevation2,
      focusRing: focusRing ?? this.focusRing,
      hoverOverlay: hoverOverlay ?? this.hoverOverlay,
      controlBorder: controlBorder ?? this.controlBorder,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
      photoBorder: photoBorder ?? this.photoBorder,
      photoPlaceholderBackground:
          photoPlaceholderBackground ?? this.photoPlaceholderBackground,
      photoPlaceholderForeground:
          photoPlaceholderForeground ?? this.photoPlaceholderForeground,
      mapOverlaySurface: mapOverlaySurface ?? this.mapOverlaySurface,
      onMapOverlay: onMapOverlay ?? this.onMapOverlay,
      mapOverlayBorder: mapOverlayBorder ?? this.mapOverlayBorder,
      status: status ?? this.status,
      matchAccent: matchAccent ?? this.matchAccent,
      sightingMarkerFill: sightingMarkerFill ?? this.sightingMarkerFill,
      markerInk: markerInk ?? this.markerInk,
      markerShadow: markerShadow ?? this.markerShadow,
      markerBadgeBorder: markerBadgeBorder ?? this.markerBadgeBorder,
      pathLine: pathLine ?? this.pathLine,
      tilesErrorSurface: tilesErrorSurface ?? this.tilesErrorSurface,
      onTilesError: onTilesError ?? this.onTilesError,
      navSurface: navSurface ?? this.navSurface,
      onNavSurface: onNavSurface ?? this.onNavSurface,
      onNavSurfaceMuted: onNavSurfaceMuted ?? this.onNavSurfaceMuted,
      onNavSelected: onNavSelected ?? this.onNavSelected,
      navDivider: navDivider ?? this.navDivider,
      navIndicator: navIndicator ?? this.navIndicator,
      navIndicatorBar: navIndicatorBar ?? this.navIndicatorBar,
      navHoverOverlay: navHoverOverlay ?? this.navHoverOverlay,
      navGroupLabel: navGroupLabel ?? this.navGroupLabel,
      navLogoPlate: navLogoPlate ?? this.navLogoPlate,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      hairlineBorder: Color.lerp(hairlineBorder, other.hairlineBorder, t)!,
      display: TextStyle.lerp(display, other.display, t)!,
      title: TextStyle.lerp(title, other.title, t)!,
      subtitle: TextStyle.lerp(subtitle, other.subtitle, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      label: TextStyle.lerp(label, other.label, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      elevation1: BoxShadow.lerpList(elevation1, other.elevation1, t)!,
      elevation2: BoxShadow.lerpList(elevation2, other.elevation2, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      hoverOverlay: Color.lerp(hoverOverlay, other.hoverOverlay, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight: Color.lerp(
        skeletonHighlight,
        other.skeletonHighlight,
        t,
      )!,
      photoBorder: Color.lerp(photoBorder, other.photoBorder, t)!,
      photoPlaceholderBackground: Color.lerp(
        photoPlaceholderBackground,
        other.photoPlaceholderBackground,
        t,
      )!,
      photoPlaceholderForeground: Color.lerp(
        photoPlaceholderForeground,
        other.photoPlaceholderForeground,
        t,
      )!,
      mapOverlaySurface: Color.lerp(
        mapOverlaySurface,
        other.mapOverlaySurface,
        t,
      )!,
      onMapOverlay: Color.lerp(onMapOverlay, other.onMapOverlay, t)!,
      mapOverlayBorder: Color.lerp(
        mapOverlayBorder,
        other.mapOverlayBorder,
        t,
      )!,
      status: StatusColors.lerp(status, other.status, t),
      matchAccent: Color.lerp(matchAccent, other.matchAccent, t)!,
      sightingMarkerFill: Color.lerp(
        sightingMarkerFill,
        other.sightingMarkerFill,
        t,
      )!,
      markerInk: Color.lerp(markerInk, other.markerInk, t)!,
      markerShadow: Color.lerp(markerShadow, other.markerShadow, t)!,
      markerBadgeBorder: Color.lerp(
        markerBadgeBorder,
        other.markerBadgeBorder,
        t,
      )!,
      pathLine: Color.lerp(pathLine, other.pathLine, t)!,
      tilesErrorSurface: Color.lerp(
        tilesErrorSurface,
        other.tilesErrorSurface,
        t,
      )!,
      onTilesError: Color.lerp(onTilesError, other.onTilesError, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
      onNavSurface: Color.lerp(onNavSurface, other.onNavSurface, t)!,
      onNavSurfaceMuted: Color.lerp(
        onNavSurfaceMuted,
        other.onNavSurfaceMuted,
        t,
      )!,
      onNavSelected: Color.lerp(onNavSelected, other.onNavSelected, t)!,
      navDivider: Color.lerp(navDivider, other.navDivider, t)!,
      navIndicator: Color.lerp(navIndicator, other.navIndicator, t)!,
      navIndicatorBar: Color.lerp(navIndicatorBar, other.navIndicatorBar, t)!,
      navHoverOverlay: Color.lerp(navHoverOverlay, other.navHoverOverlay, t)!,
      navGroupLabel: Color.lerp(navGroupLabel, other.navGroupLabel, t)!,
      navLogoPlate: Color.lerp(navLogoPlate, other.navLogoPlate, t),
    );
  }
}

/// Badge colors for one case status.
@immutable
class StatusStyle {
  const StatusStyle({
    required this.background,
    required this.foreground,
    required this.border,
  });

  /// Tinted background, foreground at least 4.5:1 on it, and a border
  /// between the two. [accent] is a brand tone; only derived tones are nudged.
  factory StatusStyle.fromAccent(Color accent, Color surface) {
    final background = Color.lerp(surface, accent, 0.14)!;
    final foreground = ensureContrast(accent, background);
    return StatusStyle(
      background: background,
      foreground: foreground,
      border: Color.lerp(background, foreground, 0.45)!,
    );
  }

  final Color background;
  final Color foreground;
  final Color border;

  StatusStyle copyWith({Color? background, Color? foreground, Color? border}) =>
      StatusStyle(
        background: background ?? this.background,
        foreground: foreground ?? this.foreground,
        border: border ?? this.border,
      );

  static StatusStyle lerp(StatusStyle a, StatusStyle b, double t) =>
      StatusStyle(
        background: Color.lerp(a.background, b.background, t)!,
        foreground: Color.lerp(a.foreground, b.foreground, t)!,
        border: Color.lerp(a.border, b.border, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is StatusStyle &&
      other.background == background &&
      other.foreground == foreground &&
      other.border == border;

  @override
  int get hashCode => Object.hash(background, foreground, border);
}

/// [StatusStyle] for every [CaseStatus].
@immutable
class StatusColors {
  /// Every [CaseStatus] must have an entry.
  StatusColors(Map<CaseStatus, StatusStyle> styles)
    : assert(CaseStatus.values.every(styles.containsKey)),
      _styles = Map.unmodifiable(styles);

  final Map<CaseStatus, StatusStyle> _styles;

  StatusStyle of(CaseStatus status) => _styles[status]!;

  StatusStyle operator [](CaseStatus status) => of(status);

  StatusColors copyWith({Map<CaseStatus, StatusStyle>? styles}) =>
      StatusColors({..._styles, ...?styles});

  static StatusColors lerp(StatusColors a, StatusColors b, double t) =>
      StatusColors({
        for (final s in CaseStatus.values)
          s: StatusStyle.lerp(a.of(s), b.of(s), t),
      });
}
