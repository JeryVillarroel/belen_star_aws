import 'package:glados/glados.dart';

import 'package:belen_star/core/util/marker_text.dart';

void main() {
  // Feature: flutter-web-client, Property 24: Marker summary text
  // **Validates: Requirements 9.16, 13.10**
  Glados2(any.letterOrDigits, any.intInRange(-1, 1000),
          ExploreConfig(numRuns: 200))
      .test('summary is a <=140 prefix; score label rules', (base, n) {
    // Build descriptions of varied length, including > 140 chars.
    final desc = base.isEmpty ? '' : List.filled(n < 0 ? 1 : n % 40 + 1, base).join(' ');
    final truncated = truncateDescription(desc);
    expect(truncated.length <= 140, isTrue);
    expect(desc.startsWith(truncated), isTrue);
    if (desc.length <= 140) expect(truncated, desc);

    final nullText = markerSummaryText(desc, null);
    expect(nullText.contains(scoreNotAvailableLabel), isTrue);
    expect(nullText.startsWith(truncated), isTrue);

    final score = n < 0 ? 0.5 : n / 10.0;
    final text = markerSummaryText(desc, score);
    expect(text.contains('$score'), isTrue);
    expect(text.contains(scoreNotAvailableLabel), isFalse);
    expect(text.startsWith(truncated), isTrue);
  });
}
