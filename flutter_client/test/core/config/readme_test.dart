import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String readme;

  setUpAll(() {
    readme = File('README.md').readAsStringSync();
  });

  test('defines table has a TILE_API_KEY row (Req 9.1)', () {
    expect(
      RegExp(r'^\| `TILE_API_KEY` \|', multiLine: true).hasMatch(readme),
      isTrue,
    );
  });

  test('flutter run example uses TILE_API_KEY and {apiKey} (Req 9.2)', () {
    final lines = readme.split('\n');
    expect(
      lines.any(
        (l) =>
            l.contains('flutter run') &&
            l.contains('--dart-define=TILE_API_KEY=') &&
            l.contains('{apiKey}'),
      ),
      isTrue,
    );
  });

  test('states the referrer restriction (Req 9.3)', () {
    expect(readme, contains('referrer'));
    expect(readme, contains('CloudFront_Origin'));
    expect(readme, contains('Restrínjala'));
  });

  test('lists the three rotation steps in order (Req 9.4)', () {
    final i1 = readme.indexOf('(1) cree una clave nueva');
    final i2 = readme.indexOf('(2) recompile y despliegue');
    final i3 = readme.indexOf('(3) revoque la clave anterior');
    expect(i1, greaterThanOrEqualTo(0));
    expect(i2, greaterThan(i1));
    expect(i3, greaterThan(i2));
  });
}
