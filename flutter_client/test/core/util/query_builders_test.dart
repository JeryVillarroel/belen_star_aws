import 'package:glados/glados.dart';

import 'package:belen_star/core/util/query_builders.dart';

final _cfg = ExploreConfig(numRuns: 200);

int _clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

void main() {
  // Feature: flutter-web-client, Property 16: Query builders
  // **Validates: Requirements 8.3, 8.4, 8.5, 9.2, 9.3**
  Glados3(any.intInRange(-1000, 1000), any.intInRange(-2000, 2000),
          any.intInRange(-100, 200), _cfg)
      .test('portal query: lat/lon iff location available, limit 1..50',
          (a, b, limit) {
    final lat = a / 10; // -100.0 .. 100.0
    final lon = b / 10; // -200.0 .. 200.0
    final valid = lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;

    final withLoc = buildPortalQuery(lat: lat, lon: lon, limit: limit);
    expect(withLoc.containsKey('lat'), valid);
    expect(withLoc.containsKey('lon'), valid);
    if (valid) {
      expect(double.parse(withLoc['lat']!), lat);
      expect(double.parse(withLoc['lon']!), lon);
    }
    expect(withLoc['limit'], _clamp(limit, 1, 50).toString());

    final noLoc = buildPortalQuery(limit: limit);
    expect(noLoc.containsKey('lat'), isFalse);
    expect(noLoc.containsKey('lon'), isFalse);
    final onlyLat = buildPortalQuery(lat: lat, limit: limit);
    expect(onlyLat.containsKey('lat'), isFalse);
    expect(onlyLat.containsKey('lon'), isFalse);
    expect(noLoc['limit'], _clamp(limit, 1, 50).toString());
  });

  Glados2(any.intInRange(0, 7), any.intInRange(-100, 300), _cfg).test(
      'case list query: status only from four statuses, limit 1..100',
      (idx, limit) {
    final candidates = <String?>[
      ...caseStatusValues,
      null,
      'activo',
      'OTHER',
    ];
    final status = candidates[idx % candidates.length];
    final q = buildCaseListQuery(status: status, limit: limit);
    expect(q.containsKey('status'), status != null && caseStatusValues.contains(status));
    if (q.containsKey('status')) {
      expect(q['status'], status);
      expect(caseStatusValues, contains(q['status']));
    }
    expect(q['limit'], _clamp(limit, 1, 100).toString());
  });
}
