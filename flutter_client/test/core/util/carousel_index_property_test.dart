import 'package:belen_star/core/util/countdown_carousel.dart';
import 'package:glados/glados.dart';

void main() {
  // Feature: flutter-web-client, Property 18: Carousel index
  // **Validates: Requirements 8.8**
  Glados3(any.intInRange(1, 50), any.intInRange(0, 50),
          any.intInRange(0, 200), ExploreConfig(numRuns: 200))
      .test('index stays in [0,n), advances by one mod n per tick, frozen when paused',
          (n, start, ticks) {
    int idx = start % n;
    for (int i = 0; i < ticks; i++) {
      final next = nextCarouselIndex(idx, n, paused: false);
      expect(next, (idx + 1) % n);
      expect(next >= 0 && next < n, isTrue);
      expect(nextCarouselIndex(next, n, paused: true), next);
      idx = next;
    }
    expect(idx, (start % n + ticks) % n);
  });
}
