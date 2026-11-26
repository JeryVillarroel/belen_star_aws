import 'package:glados/glados.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';

final DateTime _now = DateTime.utc(2025, 6, 15, 12);
const int _open = 9999; // sentinel for an open bound

void main() {
  final cfg = ExploreConfig(numRuns: 150);
  // Offsets in hours relative to now (negative = past); includes exact
  // 24h (-24) and 7d (-168) boundaries.
  final offsets = any.list(any.intInRange(-200, 6));
  final bound = any.either(any.intInRange(-200, 6), any.always(_open));

  Sighting sighting(int i, int hours, {bool useSeenAt = true}) {
    final t = _now.add(Duration(hours: hours));
    return Sighting(
      sightingId: 's$i',
      lat: 0,
      lon: 0,
      description: 'd',
      reportedAt: useSeenAt ? t.add(const Duration(days: 30)) : t,
      seenAt: useSeenAt ? t : null,
    );
  }

  List<String> ids(Iterable<Sighting> s) => [for (final x in s) x.sightingId];

  // Feature: flutter-web-client, Property 26: Sighting time filter
  // **Validates: Requirements 9.18**
  Glados3(offsets, bound, bound, cfg).test(
      'filter keeps exactly the sightings in range, preserving order',
      (hours, fromH, toH) {
    final sightings = [
      for (var i = 0; i < hours.length; i++)
        sighting(i, hours[i], useSeenAt: i.isEven)
    ];
    List<String> expected(bool Function(DateTime) inRange) => [
          for (final s in sightings)
            if (inRange(s.effectiveTime)) s.sightingId
        ];

    List<String> run(SightingFilter f) =>
        ids(filterSightings(sightings, f, now: _now));

    expect(run(const SightingFilter()), ids(sightings));

    final d24 = _now.subtract(const Duration(hours: 24));
    expect(
      run(const SightingFilter(kind: FilterKind.last24h)),
      expected((t) => !t.isBefore(d24) && !t.isAfter(_now)),
    );

    final d7 = _now.subtract(const Duration(days: 7));
    expect(
      run(const SightingFilter(kind: FilterKind.last7d)),
      expected((t) => !t.isBefore(d7) && !t.isAfter(_now)),
    );

    final from = fromH == _open ? null : _now.add(Duration(hours: fromH));
    final to = toH == _open ? null : _now.add(Duration(hours: toH));
    expect(
      run(SightingFilter(kind: FilterKind.custom, from: from, to: to)),
      expected((t) =>
          (from == null || !t.isBefore(from)) &&
          (to == null || !t.isAfter(to))),
    );
  });
}
