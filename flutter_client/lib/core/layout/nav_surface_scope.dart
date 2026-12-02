import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Re-themes [child] for the navigation surface (Req 20.4, 20.5).
///
/// Drawer, rail and bar only theme their own destinations. The logo row,
/// group label, pinned language and theme switches and sign-out read the
/// ambient `ColorScheme` and button themes, so this scope maps them to the
/// `nav*` tokens. It reads tokens only and never branches on brightness; in
/// the dark theme every token equals the ambient value, so it changes nothing.
class NavSurfaceScope extends StatelessWidget {
  const NavSurfaceScope({super.key, required this.child});

  final Widget child;

  /// Theme used inside the scope. Exposed for tests.
  static ThemeData themeFor(ThemeData base) {
    final tokens = base.extension<AppTokens>();
    if (tokens == null) return base;
    final scheme = base.colorScheme.copyWith(
      onSurface: tokens.onNavSurface,
      onSurfaceVariant: tokens.onNavSurfaceMuted,
      outline: tokens.navDivider,
      outlineVariant: tokens.navDivider,
      primary: tokens.onNavSelected,
      onPrimary: tokens.navSurface,
      secondaryContainer: tokens.navIndicator,
      onSecondaryContainer: tokens.onNavSelected,
    );
    final hoverOverlay = WidgetStateProperty.resolveWith<Color?>(
      (s) =>
          s.contains(WidgetState.hovered) ||
              s.contains(WidgetState.focused) ||
              s.contains(WidgetState.pressed)
          ? tokens.navHoverOverlay
          : null,
    );
    return base.copyWith(
      colorScheme: scheme,
      iconTheme: base.iconTheme.copyWith(color: tokens.onNavSurface),
      dividerTheme: base.dividerTheme.copyWith(color: tokens.navDivider),
      textButtonTheme: TextButtonThemeData(
        style: (base.textButtonTheme.style ?? const ButtonStyle()).copyWith(
          foregroundColor: WidgetStatePropertyAll(tokens.onNavSurface),
          overlayColor: hoverOverlay,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: (base.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
          foregroundColor: WidgetStatePropertyAll(tokens.onNavSurface),
          overlayColor: hoverOverlay,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: (base.segmentedButtonTheme.style ?? const ButtonStyle())
            .copyWith(
              backgroundColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected)
                    ? tokens.navIndicator
                    : Colors.transparent,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected)
                    ? tokens.onNavSelected
                    : tokens.onNavSurface,
              ),
              iconColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected)
                    ? tokens.onNavSelected
                    : tokens.onNavSurface,
              ),
              overlayColor: hoverOverlay,
              side: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.focused)
                    ? BorderSide(color: tokens.onNavSurface, width: 2)
                    : BorderSide(color: tokens.navDivider),
              ),
            ),
      ),
      // Popup menus capture the ambient theme when opened; pin them to the
      // base surface and text colors so they are not light on light.
      popupMenuTheme: base.popupMenuTheme.copyWith(
        color: base.popupMenuTheme.color ?? base.colorScheme.surfaceContainer,
        textStyle:
            base.popupMenuTheme.textStyle ??
            base.textTheme.labelLarge?.copyWith(
              color: base.colorScheme.onSurface,
            ),
        iconColor: base.popupMenuTheme.iconColor ?? base.colorScheme.onSurface,
      ),
      listTileTheme: base.listTileTheme.copyWith(
        iconColor: tokens.onNavSurface,
        textColor: tokens.onNavSurface,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Theme(data: themeFor(Theme.of(context)), child: child);
}
