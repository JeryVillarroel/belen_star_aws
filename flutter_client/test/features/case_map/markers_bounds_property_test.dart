import 'package:glados/glados.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:belen_star/features/case_map/bloc/map_math.dart';

final DateTime _base = DateTime.utc(2025, 1, 1);

double _lat(int v) => v / 1000.0; // -90..90
double _lon(int v) => v / 1000.0; // -180..180

void main() {
  final cfg = ExploreConfig(numRuns: 150);
  // Each sighting is encoded as one int: lat and lon units packed together.
  final sightingCodes = any.list(any.intInRange(0, 180001 * 360));

  Sighting sighting(int i, int code) => Sighting(
        sightingId: 's$i',
        lat: _lat(code ~/ 360 - 90000),
        lon: _lon(code % 360 * 1000 - 180000),
        description: 'd',
        reportedAt: _base.add(Duration(minutes: i)),
      );

  // Feature: flutter-web-client, Property 22: Map markers and bounds
  // **Validates: Requirements 9.11, 9.13, 9.20, 13.11**
  Glados3(any.intInRange(-90000, 90001), any.intInRange(-180000, 180001),
          sightingCodes, cfg)
      .test('one last-seen marker plus one per sighting; bounds are smallest box',
          (latI, lonI, codes) {
    final MapMarker last =
        MapMarker(kind: MarkerKind.lastSeen, lat: _lat(latI), lon: _lon(lonI));
    final sightings = [
      for (var i = 0; i < codes.length; i++) sighting(i, codes[i])
    ];

    final markers = pathMarkers(last, sightings);
    expect(markers.length, 1 + sightings.length);
    expect(markers.where((m) => m.kind == MarkerKind.lastSeen).length, 1);
    expect(markers.where((m) => m.kind == MarkerKind.sighting).length,
        sightings.length);

    final points = [for (final m in markers) LatLng(m.lat, m.lon)];
    final b = MapMath.boundsOf(points)!;
    for (final p in points) {
      expect(p.latitude >= b.south && p.latitude <= b.north, isTrue);
      expect(p.longitude >= b.west && p.longitude <= b.east, isTrue);
    }
    // Smallest box: each edge is touched by some point.
    expect(points.any((p) => p.latitude == b.south), isTrue);
    expect(points.any((p) => p.latitude == b.north), isTrue);
    expect(points.any((p) => p.longitude == b.west), isTrue);
    expect(points.any((p) => p.longitude == b.east), isTrue);

    final state = CaseMapState(
      status: CaseMapStatus.ready,
      lastSeen: last,
      sightings: sightings,
    );
    expect(state.isEmpty, sightings.isEmpty);
    if (sightings.isEmpty) {
      expect(markers.length, 1);
      expect(MapMath.isSinglePoint(b), isTrue);
    }
  });

  // Feature: flutter-web-client, Property 22: Map markers and bounds
  // **Validates: Requirements 9.11, 9.13, 9.20, 13.11**
  Glados2(any.intInRange(-90000, 90001), any.intInRange(-180000, 180001), cfg)
      .test('single point gives degenerate bounds', (latI, lonI) {
    final b = MapMath.boundsOf([LatLng(_lat(latI), _lon(lonI))])!;
    expect(MapMath.isSinglePoint(b), isTrue);
    expect(b.south, b.north);
    expect(b.west, b.east);
    expect(MapMath.boundsOf(const []), isNull);
  });
}
