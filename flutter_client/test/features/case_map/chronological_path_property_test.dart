import 'package:glados/glados.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';

final DateTime _base = DateTime.utc(2025, 1, 1);

void main() {
  final cfg = ExploreConfig(numRuns: 150);
  // Each sighting: minute offset (duplicates likely) packed with a seenAt flag.
  final codes = any.list(any.intInRange(0, 400));

  // Feature: flutter-web-client, Property 27: Chronological path
  // **Validates: Requirements 9.19**
  Glados(codes, cfg).test('path starts at last seen, then ascending sightings',
      (list) {
    final sightings = [
      for (var i = 0; i < list.length; i++)
        Sighting(
          sightingId: 's$i',
          lat: (i % 90).toDouble(),
          lon: (i % 180).toDouble(),
          description: 'd',
          reportedAt: _base.add(Duration(minutes: list[i] ~/ 2)),
          seenAt: list[i].isOdd
              ? _base.add(Duration(minutes: list[i] ~/ 2 + 7))
              : null,
        )
    ];
    const last = MapMarker(kind: MarkerKind.lastSeen, lat: 1, lon: 2);

    final path = pathMarkers(last, sightings);
    expect(path.length, sightings.length + 1);
    expect(path.first.kind, MarkerKind.lastSeen);

    final rest = path.skip(1).toList();
    for (var i = 0; i < rest.length; i++) {
      expect(rest[i].kind, MarkerKind.sighting);
      expect(rest[i].order, i + 1);
      if (i > 0) {
        expect(rest[i - 1].time!.isAfter(rest[i].time!), isFalse);
      }
    }
    expect([for (final m in rest) m.sightingId]..sort(),
        [for (final s in sightings) s.sightingId]..sort());

    final sorted = chronological(sightings);
    expect(sorted.length, sightings.length);
    for (var i = 1; i < sorted.length; i++) {
      expect(sorted[i - 1].effectiveTime.isAfter(sorted[i].effectiveTime),
          isFalse);
    }
  });
}
