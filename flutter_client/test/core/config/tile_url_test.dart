import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/config/tile_config.dart';
import 'package:belen_star/core/config/tile_url.dart';
import 'package:flutter/widgets.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('tileUrlFor', () {
    test('dark returns the dark template', () {
      expect(tileUrlFor(Brightness.dark), AppConfig.tileUrlDark);
    });

    test('light returns the light template', () {
      expect(tileUrlFor(Brightness.light), AppConfig.tileUrlLight);
    });

    test('dark and light templates differ', () {
      expect(
        tileUrlFor(Brightness.dark),
        isNot(tileUrlFor(Brightness.light)),
      );
    });

    test('empty dark define falls back to the dark_all template', () {
      final resolved = TileConfig.resolve(
        template: '',
        apiKey: '',
        fallback: AppConfig.fallbackTileUrlDark,
      );
      expect(resolved, AppConfig.fallbackTileUrlDark);
      expect(resolved, contains('dark_all'));
    });

    // Without --dart-define=TILE_URL_DARK the resolved dark URL is the
    // fallback (these tests run with no defines).
    test('dark uses the fallback when no dark define is set', () {
      expect(tileUrlFor(Brightness.dark), AppConfig.fallbackTileUrlDark);
    });
  });
}
