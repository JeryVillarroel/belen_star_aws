import 'package:belen_star/core/util/countdown_carousel.dart';
import 'package:glados/glados.dart';

final DateTime _base = DateTime.utc(2025, 1, 1);

void main() {
  // Feature: flutter-web-client, Property 14: Resend countdown
  // **Validates: Requirements 6.3, 6.4, 10.5**
  Glados2(any.intInRange(-600000, 600000), any.intInRange(-600000, 600000),
          ExploreConfig(numRuns: 200))
      .test('remaining is never negative; resend enabled iff now >= availableAt',
          (nowMs, availMs) {
    final now = _base.add(Duration(milliseconds: nowMs));
    final avail = _base.add(Duration(milliseconds: availMs));
    final remaining = resendRemainingSeconds(now, avail);
    expect(remaining >= 0, isTrue);
    expect(canResend(now, avail), nowMs >= availMs);
    // Zero remaining exactly when resend is allowed.
    expect(remaining == 0, canResend(now, avail));
  });
}
