import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Validates: Requirements 10.4, 10.5, 10.6
  group('ThemeModeCodec.decode', () {
    test('null decodes to light', () {
      expect(ThemeModeCodec.decode(null), ThemeMode.light);
    });

    test('unknown, empty and malformed strings decode to light', () {
      for (final s in ['', 'auto', 'Dark', 'LIGHT', ' system', 'system ']) {
        expect(ThemeModeCodec.decode(s), ThemeMode.light, reason: '"$s"');
      }
    });

    test('system decodes to system', () {
      expect(ThemeModeCodec.decode('system'), ThemeMode.system);
    });

    test('light and dark decode to themselves', () {
      expect(ThemeModeCodec.decode('light'), ThemeMode.light);
      expect(ThemeModeCodec.decode('dark'), ThemeMode.dark);
    });
  });
}
