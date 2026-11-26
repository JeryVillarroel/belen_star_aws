import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:glados/glados.dart';

void main() {
  // Feature: flutter-web-client, Property 23: Marker styling
  // **Validates: Requirements 9.14, 9.15**
  Glados3(any.intInRange(0, 1 << 20), any.bool, any.bool,
          ExploreConfig(numRuns: 200))
      .test('sighting and last-seen markers are styled distinctly',
          (seed, likely, showPath) {
    final MapMarker sighting = MapMarker(
      kind: MarkerKind.sighting,
      lat: (seed % 180) - 90.0,
      lon: (seed % 360) - 180.0,
      order: seed % 50 + 1,
      likelyMatch: likely,
    );
    final MapMarker lastSeen = MapMarker(
      kind: MarkerKind.lastSeen,
      lat: (seed % 180) - 90.0,
      lon: (seed % 360) - 180.0,
    );
    final MarkerStyle s = markerStyleFor(sighting, showPath: showPath);
    final MarkerStyle l = markerStyleFor(lastSeen, showPath: showPath);

    // Req 9.14: sighting color is bright golden yellow; last seen differs.
    expect(s.colorValue, 0xFFFFD100);
    expect(l.colorValue, isNot(0xFFFFD100));
    expect(l.isPin, isTrue);
    expect(s.isPin, isFalse);

    // Req 9.15: likely match is larger, with accent ring and badge.
    if (likely) {
      expect(s.size, greaterThan(sightingMarkerSize));
      expect(s.accentRing, isTrue);
      expect(s.badge, isTrue);
    } else {
      expect(s.size, sightingMarkerSize);
      expect(s.accentRing, isFalse);
      expect(s.badge, isFalse);
    }
  });
}
