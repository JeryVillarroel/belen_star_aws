import 'package:glados/glados.dart';

import 'package:belen_star/core/util/geo.dart';

void main() {
  // Feature: flutter-web-client, Property 17: Distance formatting
  // **Validates: Requirements 8.3**
  Glados2(any.intInRange(0, 20000), any.intInRange(0, 1000000),
          ExploreConfig(numRuns: 200))
      .test('one decimal place and parses within 0.05', (whole, frac) {
    final km = whole + frac / 1000000.0;
    final s = formatDistanceKm(km);
    expect(RegExp(r'^\d+\.\d$').hasMatch(s), isTrue, reason: s);
    expect((double.parse(s) - km).abs() <= 0.05 + 1e-9, isTrue,
        reason: '$km -> $s');
    expect(formatDistanceKmLabel(km), '$s km');
  });
}
