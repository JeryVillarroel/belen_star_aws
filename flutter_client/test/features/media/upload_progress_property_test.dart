import 'package:glados/glados.dart';

import 'package:belen_star/features/media/data/media_uploader.dart';

void main() {
  final ExploreConfig cfg = ExploreConfig(numRuns: 200);

  // Feature: flutter-web-client, Property 34: Upload progress
  // **Validates: Requirements 12.5**
  Glados3(any.intInRange(1, 5000000), any.intInRange(0, 5000000),
          any.intInRange(0, 5000000), cfg)
      .test('percent in 0..100, monotone in sent, 100 at total', (total, a, b) {
    final int s1 = a % (total + 1);
    final int s2 = b % (total + 1);
    final int lo = s1 < s2 ? s1 : s2;
    final int hi = s1 < s2 ? s2 : s1;
    final int pLo = progressPercent(lo, total);
    final int pHi = progressPercent(hi, total);
    if (pLo < 0 || pLo > 100 || pHi < 0 || pHi > 100) {
      throw StateError('out of range: $pLo $pHi');
    }
    if (pLo > pHi) throw StateError('not monotone: $pLo > $pHi');
    if (progressPercent(total, total) != 100) {
      throw StateError('not 100 at total=$total');
    }
    if (progressPercent(total + a, total) != 100) {
      throw StateError('not 100 when sent>total');
    }
  });

  // Feature: flutter-web-client, Property 34: Upload progress
  // **Validates: Requirements 12.5**
  Glados2(any.intInRange(-1000, 5000000), any.intInRange(-1000, 0), cfg).test(
      '0 when total is unknown or not positive', (sent, total) {
    if (progressPercent(sent, total) != 0) {
      throw StateError('expected 0 for sent=$sent total=$total');
    }
  });
}
