// Task 15.7: navigation surface values per theme (Req 20.3 to 20.7, 20.23).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:belen_star/core/theme/neutral_scale.dart';

void main() {
  final light = AppTheme.light();
  final dark = AppTheme.dark();
  final lt = light.extension<AppTokens>()!;
  final dt = dark.extension<AppTokens>()!;

  group('light nav surface', () {
    test('is the dark green and differs from the content background', () {
      expect(lt.navSurface, BrandColors.forestGreen);
      expect(lt.navSurface, isNot(light.colorScheme.surface));
      expect(lt.navSurface, isNot(light.scaffoldBackgroundColor));
      expect(lt.navSurface, isNot(light.colorScheme.surfaceContainerHighest));
      // Dark green: much darker than the page background.
      expect(
        lt.navSurface.computeLuminance(),
        lessThan(light.colorScheme.surface.computeLuminance()),
      );
    });

    test('logo plate is a light color; amber indicator bar', () {
      expect(lt.navLogoPlate, BrandColors.lightSurface);
      expect(lt.navIndicatorBar, BrandColors.goldenAmber);
    });
  });

  group('dark nav values are unchanged', () {
    test('map to the existing dark theme values', () {
      expect(dt.navSurface, BrandColors.darkSurface);
      expect(dt.navSurface, dark.colorScheme.surfaceContainerHighest);
      expect(dt.navLogoPlate, isNull);
      expect(dt.navIndicatorBar, dark.colorScheme.primary);
      expect(dt.navIndicator, dark.colorScheme.primary.withValues(alpha: 0.20));
    });
  });

  for (final e in {'light': light, 'dark': dark}.entries) {
    final theme = e.value;
    final t = theme.extension<AppTokens>()!;
    group('${e.key} bar, rail and drawer', () {
      test('share the navSurface background', () {
        expect(theme.navigationBarTheme.backgroundColor, t.navSurface);
        expect(theme.navigationRailTheme.backgroundColor, t.navSurface);
        expect(theme.navigationDrawerTheme.backgroundColor, t.navSurface);
      });

      test('text and icons reach 4.5:1, divider and bar 3:1 (light)', () {
        final bg = t.navSurface;
        final active = Color.alphaBlend(t.navIndicator, bg);
        expect(contrastRatio(t.onNavSurface, bg), greaterThanOrEqualTo(4.5));
        expect(
          contrastRatio(t.onNavSurfaceMuted, bg),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(t.onNavSelected, active),
          greaterThanOrEqualTo(4.5),
        );
        if (e.key == 'light') {
          expect(contrastRatio(t.navDivider, bg), greaterThanOrEqualTo(3));
          expect(contrastRatio(t.navIndicatorBar, bg), greaterThanOrEqualTo(3));
        }
      });
    });
  }
}
