import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:belen_star/core/theme/neutral_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Requirements 2.6, 5.11, 5.18, 3.7.
void main() {
  final themes = <String, ThemeData Function()>{
    'light': AppTheme.light,
    'dark': AppTheme.dark,
  };

  const selected = <WidgetState>{WidgetState.selected};
  const unselected = <WidgetState>{};

  for (final entry in themes.entries) {
    group('AppTheme.${entry.key}', () {
      late ThemeData theme;
      setUp(() => theme = entry.value());

      test('exposes AppTokens', () {
        expect(theme.extension<AppTokens>(), isNotNull);
      });

      test('navigation bar, rail and drawer share colors', () {
        final bar = theme.navigationBarTheme;
        final rail = theme.navigationRailTheme;
        final drawer = theme.navigationDrawerTheme;

        expect(bar.backgroundColor, isNotNull);
        expect(rail.backgroundColor, bar.backgroundColor);
        expect(drawer.backgroundColor, bar.backgroundColor);

        expect(bar.indicatorColor, isNotNull);
        expect(rail.indicatorColor, bar.indicatorColor);
        expect(drawer.indicatorColor, bar.indicatorColor);

        // Task 1.5: the selected tone is primary nudged to 4.5:1 (see
        // AppTheme accent). Unchanged where primary already passes (light),
        // lighter in dark where illuminatedGreen alone is only about 2.6:1.
        void expectPrimaryTone(Color? c) {
          final primary = theme.colorScheme.primary;
          if (theme.brightness == Brightness.light) {
            // Requirement 20.3/20.4 (replaces 5.12 and 5.14 for the light
            // theme, Requirement 1.8): the selected tone is the light
            // foreground on the dark-green nav surface, not primary.
            expect(c, theme.extension<AppTokens>()!.onNavSelected);
          } else {
            expect(
              c!.computeLuminance(),
              greaterThan(primary.computeLuminance()),
            );
          }
        }

        final selIcon = bar.iconTheme!.resolve(selected)!.color;
        final unselIcon = bar.iconTheme!.resolve(unselected)!.color;
        expectPrimaryTone(selIcon);
        expect(rail.selectedIconTheme!.color, selIcon);
        expect(drawer.iconTheme!.resolve(selected)!.color, selIcon);
        expect(rail.unselectedIconTheme!.color, unselIcon);
        expect(drawer.iconTheme!.resolve(unselected)!.color, unselIcon);

        final selLabel = bar.labelTextStyle!.resolve(selected)!.color;
        final unselLabel = bar.labelTextStyle!.resolve(unselected)!.color;
        expectPrimaryTone(selLabel);
        expect(rail.selectedLabelTextStyle!.color, selLabel);
        expect(drawer.labelTextStyle!.resolve(selected)!.color, selLabel);
        expect(rail.unselectedLabelTextStyle!.color, unselLabel);
        expect(drawer.labelTextStyle!.resolve(unselected)!.color, unselLabel);
      });

      test('app bar uses surface background and neutral foreground', () {
        final bar = theme.appBarTheme;
        final surface = theme.brightness == Brightness.dark
            ? BrandColors.darkSurface
            : BrandColors.lightSurface;
        expect(bar.backgroundColor, surface);
        expect(bar.foregroundColor, theme.colorScheme.onSurface);
        expect(bar.foregroundColor, isNot(theme.colorScheme.primary));
        expect(bar.foregroundColor, isNot(theme.colorScheme.secondary));
      });
    });
  }

  group('ensureContrast', () {
    test('reaches 4.5:1 for low-contrast derived tones', () {
      for (final b in Brightness.values) {
        final bg = b == Brightness.dark
            ? BrandColors.deepNightBlue
            : BrandColors.lightBackground;
        final weak = Color.lerp(bg, const Color(0xFF808080), 0.2)!;
        expect(contrastRatio(weak, bg), lessThan(4.5));
        final fixed = ensureContrast(weak, bg);
        expect(contrastRatio(fixed, bg), greaterThanOrEqualTo(4.5));
      }
    });

    test('returns passing colors unchanged', () {
      expect(
        ensureContrast(BrandColors.lightText, BrandColors.lightBackground),
        BrandColors.lightText,
      );
    });

    test('does not alter BrandColors', () {
      ensureContrast(BrandColors.goldenAmber, BrandColors.cream);
      ensureContrast(BrandColors.warmOrange, BrandColors.lightBackground);
      expect(BrandColors.forestGreen, const Color(0xFF1E3F20));
      expect(BrandColors.warmOrange, const Color(0xFFF05A28));
      expect(BrandColors.lightBackground, const Color(0xFFFFFFFF));
      expect(BrandColors.lightSurface, const Color(0xFFF7F5EF));
      expect(BrandColors.lightText, const Color(0xFF1B1B1B));
      expect(BrandColors.deepNightBlue, const Color(0xFF0B1621));
      expect(BrandColors.illuminatedGreen, const Color(0xFF2E7D32));
      expect(BrandColors.brightOrange, const Color(0xFFF15A24));
      expect(BrandColors.brightGoldenYellow, const Color(0xFFFFD100));
      expect(BrandColors.goldenAmber, const Color(0xFFFFB81C));
      expect(BrandColors.darkSurface, const Color(0xFF13222F));
      expect(BrandColors.darkText, const Color(0xFFF2F2F2));
    });
  });
}
