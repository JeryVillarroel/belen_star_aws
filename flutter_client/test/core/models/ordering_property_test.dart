
import 'package:glados/glados.dart';

import 'package:belen_star/core/models/models.dart';
import 'package:belen_star/core/models/ordering.dart';

// Feature: flutter-web-client, Property 20: History and sighting ordering
// **Validates: Requirements 9.5, 13.7**

final _config = ExploreConfig(numRuns: 150);

// Small time range so ties occur.
DateTime _t(Random r) =>
    DateTime.fromMillisecondsSinceEpoch(r.nextInt(30) * 60000, isUtc: true);

List<HistoryEntry> _history(Random r) => [
      for (var i = 0; i < r.nextInt(25); i++)
        HistoryEntry(eventType: 'E$i', timestamp: _t(r)),
    ];

List<Sighting> _sightings(Random r) => [
      for (var i = 0; i < r.nextInt(25); i++)
        Sighting(
          sightingId: 's$i',
          lat: 0,
          lon: 0,
          description: 'd',
          reportedAt: _t(r),
          seenAt: r.nextBool() ? _t(r) : null,
        ),
    ];

void main() {
  Glados(any.int, _config).test('history is an ascending permutation', (seed) {
    final input = _history(Random(seed));
    final out = sortHistoryAscending(input);
    expect(out.length, input.length);
    expect([...out.map((e) => e.eventType)]..sort(),
        equals([...input.map((e) => e.eventType)]..sort()));
    for (var i = 1; i < out.length; i++) {
      expect(out[i - 1].timestamp.isAfter(out[i].timestamp), isFalse);
    }
  });

  Glados(any.int, _config).test('sightings are a newest-first permutation',
      (seed) {
    final input = _sightings(Random(seed));
    final out = sortSightingsNewestFirst(input);
    expect(out.length, input.length);
    expect([...out.map((e) => e.sightingId)]..sort(),
        equals([...input.map((e) => e.sightingId)]..sort()));
    for (var i = 1; i < out.length; i++) {
      expect(out[i - 1].effectiveTime.isBefore(out[i].effectiveTime), isFalse);
    }
  });
}
