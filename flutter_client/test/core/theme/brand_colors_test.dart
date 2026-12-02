import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Validates: Requirements 3.1, 18.3
  group('BrandColors values are unchanged', () {
    final expected = <String, (Color, int)>{
      'forestGreen': (BrandColors.forestGreen, 0xFF1E3F20),
      'warmOrange': (BrandColors.warmOrange, 0xFFF05A28),
      'lightBackground': (BrandColors.lightBackground, 0xFFFFFFFF),
      'lightSurface': (BrandColors.lightSurface, 0xFFF7F5EF),
      'lightText': (BrandColors.lightText, 0xFF1B1B1B),
      'deepNightBlue': (BrandColors.deepNightBlue, 0xFF0B1621),
      'illuminatedGreen': (BrandColors.illuminatedGreen, 0xFF2E7D32),
      'brightOrange': (BrandColors.brightOrange, 0xFFF15A24),
      'brightGoldenYellow': (BrandColors.brightGoldenYellow, 0xFFFFD100),
      'softLightBeam': (BrandColors.softLightBeam, 0xFFFFF5D1),
      'goldenAmber': (BrandColors.goldenAmber, 0xFFFFB81C),
      'cream': (BrandColors.cream, 0xFFFDF0CD),
      'darkSurface': (BrandColors.darkSurface, 0xFF13222F),
      'darkText': (BrandColors.darkText, 0xFFF2F2F2),
    };

    for (final entry in expected.entries) {
      test(entry.key, () {
        expect(entry.value.$1, Color(entry.value.$2));
      });
    }
  });
}
