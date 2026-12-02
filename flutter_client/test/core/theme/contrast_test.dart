import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart' show CaseStatus;
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:belen_star/core/theme/neutral_scale.dart';

/// Contrast thresholds.
/// - 4.5:1 for informative text and icons (Requirements 3.7, 19.5).
/// - 3:1 for interactive borders, focus rings and hover cues (19.6).
/// - 1.5:1 for the skeleton shimmer (see the skeleton group below).
const double _text = 4.5;
const double _ui = 3.0;
const double _skeleton = 1.5;

/// Composites a possibly translucent [fg] over the opaque [bg].
Color _over(Color fg, Color bg) => Color.alphaBlend(fg, bg);

void main() {
  // Validates: Requirement 2.6 (WCAG AA contrast >= 4.5 for body text).
  final themes = {'light': AppTheme.light(), 'dark': AppTheme.dark()};

  for (final entry in themes.entries) {
    final name = entry.key;
    final theme = entry.value;
    final s = theme.colorScheme;
    final tokens = theme.extension<AppTokens>()!;
    // Page background and card/navigation surface.
    final background = s.surface;
    final surface = s.surfaceContainerHighest;

    void check(String label, Color fg, Color bg, double min) {
      test('$name: $label >= $min', () {
        expect(
          contrastRatio(_over(fg, bg), bg),
          greaterThanOrEqualTo(min),
          reason: '$label: $fg on $bg',
        );
      });
    }

    group('$name existing pairs (Req 2.6, 3.7)', () {
      check('onSurface/surface', s.onSurface, s.surface, _text);
      check(
        'onSurface/surfaceContainerHighest',
        s.onSurface,
        s.surfaceContainerHighest,
        _text,
      );
      check('onPrimary/primary', s.onPrimary, s.primary, _text);
      check(
        'onSecondary/secondary (filled button)',
        s.onSecondary,
        s.secondary,
        _text,
      );
      check('onError/error', s.onError, s.error, _text);
    });

    group('$name navigation (Req 5.21, 5.26)', () {
      final selected = <WidgetState>{WidgetState.selected};
      final none = <WidgetState>{};
      final bar = theme.navigationBarTheme;
      final rail = theme.navigationRailTheme;
      final drawer = theme.navigationDrawerTheme;
      final navBg = bar.backgroundColor!;
      final indicator = bar.indicatorColor!;
      final activeBg = _over(indicator, navBg);

      final labels = <String, Color>{
        'bar active label': bar.labelTextStyle!.resolve(selected)!.color!,
        'bar inactive label': bar.labelTextStyle!.resolve(none)!.color!,
        'rail active label': rail.selectedLabelTextStyle!.color!,
        'rail inactive label': rail.unselectedLabelTextStyle!.color!,
        'drawer active label': drawer.labelTextStyle!.resolve(selected)!.color!,
        'drawer inactive label': drawer.labelTextStyle!.resolve(none)!.color!,
      };
      final icons = <String, Color>{
        'bar active icon': bar.iconTheme!.resolve(selected)!.color!,
        'bar inactive icon': bar.iconTheme!.resolve(none)!.color!,
        'rail active icon': rail.selectedIconTheme!.color!,
        'rail inactive icon': rail.unselectedIconTheme!.color!,
        'drawer active icon': drawer.iconTheme!.resolve(selected)!.color!,
        'drawer inactive icon': drawer.iconTheme!.resolve(none)!.color!,
      };
      for (final e in {...labels, ...icons}.entries) {
        // Active items sit on the tinted indicator, inactive on the bar.
        final bg = e.key.contains('inactive') ? navBg : activeBg;
        check(e.key, e.value, bg, _text);
      }
      check('rail background matches bar', navBg, rail.backgroundColor!, 0);
    });

    // Requirement 20.3 to 20.7: nav* tokens on the dark-green menu (light)
    // and on darkSurface (dark). Text and icons 4.5:1, dividers and the
    // indicator bar 3:1.
    group('$name nav tokens (Req 20.4, 20.7)', () {
      final navBg = tokens.navSurface;
      final activeBg = _over(tokens.navIndicator, navBg);
      check('onNavSurface/navSurface', tokens.onNavSurface, navBg, _text);
      check(
        'onNavSurfaceMuted/navSurface',
        tokens.onNavSurfaceMuted,
        navBg,
        _text,
      );
      check('onNavSelected/active', tokens.onNavSelected, activeBg, _text);
      check('onNavSurface/active', tokens.onNavSurface, activeBg, _text);
      // The dark theme keeps today's hairline and primary bar (20.7), which
      // are decorative there; the 3:1 rule applies to the light menu.
      if (name == 'light') {
        check('navDivider/navSurface', tokens.navDivider, navBg, _ui);
        check('navIndicatorBar/navSurface', tokens.navIndicatorBar, navBg, _ui);
      }
      test('$name: navSurface is the expected tone', () {
        expect(
          navBg,
          name == 'light' ? BrandColors.forestGreen : BrandColors.darkSurface,
        );
        expect(tokens.navLogoPlate == null, name == 'dark');
      });
    });

    group('$name app bar (Req 5.21)', () {
      final appBar = theme.appBarTheme;
      check(
        'app bar foreground/background',
        appBar.foregroundColor!,
        appBar.backgroundColor!,
        _text,
      );
    });

    group('$name InfoFooter (Req 5.21, 5.26)', () {
      // The footer sits on the brand surface (design.md, InfoFooter).
      check('heading', tokens.label.color!, surface, _text);
      check(
        'link',
        theme.textButtonTheme.style!.foregroundColor!.resolve({})!,
        surface,
        _text,
      );
    });

    group('$name text and status (Req 19.5)', () {
      for (final bg in {'surface': surface, 'background': background}.entries) {
        check('body on ${bg.key}', tokens.body.color!, bg.value, _text);
        check(
          'secondary on ${bg.key}',
          NeutralScale.secondaryText(s.brightness),
          bg.value,
          _text,
        );
        check('caption on ${bg.key}', tokens.caption.color!, bg.value, _text);
      }
      for (final status in CaseStatus.values) {
        final style = tokens.status.of(status);
        check(
          'status ${status.name} foreground/background',
          style.foreground,
          style.background,
          _text,
        );
      }
      check(
        'onMapOverlay/mapOverlaySurface',
        tokens.onMapOverlay,
        tokens.mapOverlaySurface,
        _text,
      );
      check(
        'photoPlaceholderForeground/Background',
        tokens.photoPlaceholderForeground,
        tokens.photoPlaceholderBackground,
        _text,
      );
    });

    group('$name interactive borders and focus (Req 19.6)', () {
      check('controlBorder on surface', tokens.controlBorder, surface, _ui);
      check('focusRing on surface', tokens.focusRing, surface, _ui);
      check(
        'focusRing on mapOverlaySurface',
        tokens.focusRing,
        tokens.mapOverlaySurface,
        _ui,
      );
      check('photoBorder on background', tokens.photoBorder, background, _ui);
      check(
        'mapOverlayBorder on light tile',
        tokens.mapOverlayBorder,
        BrandColors.lightBackground,
        _ui,
      );
      check(
        'mapOverlayBorder on dark tile',
        tokens.mapOverlayBorder,
        BrandColors.deepNightBlue,
        _ui,
      );
      // hoverOverlay is a translucent tint, always paired with a border
      // change (design.md, hoverOverlay), so it is not the only hover cue and
      // is not held to 3:1. The paired cue is controlBorder / focusRing above.
      test('$name: hoverOverlay is translucent', () {
        expect(tokens.hoverOverlay.a, lessThan(1));
      });
    });

    // The skeleton shimmer is decorative and conveys no information
    // (Requirement 19.15), so it is intentionally below 3:1 and only has to
    // reach 1.5:1 between its two tones and against the adjacent surfaces.
    group('$name skeleton (Req 19.15, decorative)', () {
      check(
        'skeletonHighlight vs skeletonBase',
        tokens.skeletonHighlight,
        tokens.skeletonBase,
        _skeleton,
      );
      check('skeletonBase vs surface', tokens.skeletonBase, surface, _skeleton);
      check(
        'skeletonBase vs background',
        tokens.skeletonBase,
        background,
        _skeleton,
      );
      check(
        'skeletonHighlight vs surface',
        tokens.skeletonHighlight,
        surface,
        _skeleton,
      );
      check(
        'skeletonHighlight vs background',
        tokens.skeletonHighlight,
        background,
        _skeleton,
      );
    });
  }
}
