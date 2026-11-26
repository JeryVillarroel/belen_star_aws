import 'package:glados/glados.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';

final _now = DateTime.utc(2025, 1, 10, 12);
final _cfg = ExploreConfig(numRuns: 150);

Sighting _s(String id, Duration ago) => Sighting(
      sightingId: id,
      lat: 10,
      lon: 20,
      description: 'd',
      reportedAt: _now.subtract(ago),
      likelyMatch: false,
    );

final _all = [
  _s('old', const Duration(days: 10)),
  _s('week', const Duration(days: 3)),
  _s('day', const Duration(hours: 2)),
];
const _ids = ['old', 'week', 'day', 'ghost'];
const _last = MapMarker(kind: MarkerKind.lastSeen, lat: 1, lon: 2);

// op: 0..3 marker select, 4..7 list select, 8..10 filter change.
CaseMapEvent _event(int op) {
  if (op < 4) return MarkerSelected(_ids[op]);
  if (op < 8) return ListItemSelected(_ids[op - 4]);
  return FilterChanged(const [
    SightingFilter(),
    SightingFilter(kind: FilterKind.last24h),
    SightingFilter(kind: FilterKind.last7d),
  ][op - 8]);
}

void main() {
  // Feature: flutter-web-client, Property 25: Marker and list selection stay in sync
  // **Validates: Requirements 9.17**
  Glados(any.list(any.intInRange(0, 11)), _cfg).test(
      'selectedId is null or visible, and equals the last selected visible id '
      'regardless of source', (ops) async {
    final bloc = CaseMapBloc(clock: () => _now);
    final states = <CaseMapState>[];
    final sub = bloc.stream.listen(states.add);
    bloc.add(Loaded(lastSeen: _last, sightings: _all));
    await Future<void>.delayed(Duration.zero);

    String? expected;
    for (final op in ops) {
      final before = states.length;
      bloc.add(_event(op));
      await Future<void>.delayed(Duration.zero);
      final e = _event(op);
      final st = bloc.state;
      final visibleIds = st.visible.map((x) => x.sightingId).toSet();
      if (e is MarkerSelected || e is ListItemSelected) {
        final id = e is MarkerSelected
            ? e.sightingId
            : (e as ListItemSelected).sightingId;
        if (visibleIds.contains(id)) {
          expected = id;
          expect(st.selectedId, id);
          expect(st.selectionSource,
              e is MarkerSelected ? SelectionSource.map : SelectionSource.list);
        } else {
          expect(states.length, before, reason: 'invisible id is ignored');
          expect(st.selectedId, expected);
        }
      } else {
        if (expected != null && !visibleIds.contains(expected)) {
          expected = null;
        }
        expect(st.selectedId, expected);
      }
      expect(st.selectedId == null || visibleIds.contains(st.selectedId),
          isTrue);
    }
    await sub.cancel();
    await bloc.close();
  });
}
