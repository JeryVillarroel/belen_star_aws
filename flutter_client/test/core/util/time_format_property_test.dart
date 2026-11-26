import 'package:glados/glados.dart';

import 'package:belen_star/core/util/time_format.dart';

void main() {
  // Feature: flutter-web-client, Property 21: Local time display preserves the instant
  // **Validates: Requirements 9.8**
  Glados2(any.intInRange(0, 4102444800), any.intInRange(-720, 841),
          ExploreConfig(numRuns: 200))
      .test('hover is UTC ISO of same instant; local is instant shifted by offset',
          (seconds, offsetMinutes) {
    final instant =
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000 + 123, isUtc: true);
    final offset = Duration(minutes: offsetMinutes);
    final d = timeDisplay(instant, offset: offset);

    // Hover text round-trips to the same instant.
    expect(d.utcIso, instant.toIso8601String());
    expect(d.utcIso.endsWith('Z'), isTrue);
    expect(parseInstant(d.utcIso), instant);

    // Local text equals the shifted instant, truncated to the minute.
    expect(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$').hasMatch(d.local),
        isTrue,
        reason: d.local);
    final local = DateTime.parse('${d.local.replaceFirst(' ', 'T')}:00Z');
    final shifted = instant.add(offset);
    final expected = DateTime.utc(shifted.year, shifted.month, shifted.day,
        shifted.hour, shifted.minute);
    expect(local, expected);
    // Local minus offset is within a minute of the instant.
    final diff = instant.difference(local.subtract(offset));
    expect(diff >= Duration.zero && diff < const Duration(minutes: 1), isTrue,
        reason: '$diff');
  });
}
