import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:flutter/material.dart';
import 'package:glados/glados.dart';

void main() {
  final modes = any.choose(ThemeMode.values);
  final brightnesses = any.choose(Brightness.values);

  // Feature: flutter-web-client, Property 41: Theme mode codec and effective theme
  // **Validates: Requirements 2.4, 2.5, 9.22**
  Glados(modes, ExploreConfig(numRuns: 100)).test(
    'encode/decode round trips for every mode',
    (mode) {
      final encoded = ThemeModeCodec.encode(mode);
      expect(['light', 'dark', 'system'], contains(encoded));
      expect(ThemeModeCodec.decode(encoded), mode);
    },
  );

  // Feature: sidebar-public-pages-nav, Property 2: ThemeModeCodec round-trip
  // **Validates: Requirements 10.8**
  Glados(modes, ExploreConfig(numRuns: 100)).test(
    'decode(encode(mode)) == mode',
    (mode) {
      expect(ThemeModeCodec.decode(ThemeModeCodec.encode(mode)), mode);
    },
  );

  // Feature: flutter-web-client, Property 41: Theme mode codec and effective theme
  Glados(any.nonEmptyLetterOrDigits, ExploreConfig(numRuns: 100)).test(
    'unknown strings decode to light',
    (s) {
      if (s == 'light' || s == 'dark' || s == 'system') return;
      expect(ThemeModeCodec.decode(s), ThemeMode.light);
    },
  );

  test('null decodes to light', () {
    expect(ThemeModeCodec.decode(null), ThemeMode.light);
  });

  // Feature: flutter-web-client, Property 41: Theme mode codec and effective theme
  Glados2(modes, brightnesses, ExploreConfig(numRuns: 100)).test(
    'effective brightness is explicit mode or platform when system',
    (mode, platform) {
      final eff = ThemeModeCodec.effectiveBrightness(mode, platform);
      switch (mode) {
        case ThemeMode.light:
          expect(eff, Brightness.light);
        case ThemeMode.dark:
          expect(eff, Brightness.dark);
        case ThemeMode.system:
          expect(eff, platform);
      }
      // Logo follows the effective brightness (Req 2.2, 2.3).
      expect(
        AppTheme.logoAsset(eff),
        eff == Brightness.dark
            ? AppTheme.darkLogoAsset
            : AppTheme.lightLogoAsset,
      );
    },
  );
}
