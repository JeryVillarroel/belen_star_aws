import 'package:belen_star/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig defaults (no --dart-define)', () {
    test('tileApiKey is empty', () {
      expect(AppConfig.tileApiKey, '');
    });

    test('tile URLs equal the CARTO fallbacks', () {
      expect(AppConfig.tileUrlLight,
          'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png');
      expect(AppConfig.tileUrlDark,
          'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png');
      expect(AppConfig.tileUrlLight, AppConfig.fallbackTileUrlLight);
      expect(AppConfig.tileUrlDark, AppConfig.fallbackTileUrlDark);
    });

    test('tileAttribution equals the CARTO attribution', () {
      expect(AppConfig.tileAttribution, '© OpenStreetMap contributors © CARTO');
    });
  });
}
