import 'package:glados/glados.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';

final _now = DateTime.utc(2025, 1, 10, 12);
final _cfg = ExploreConfig(numRuns: 100);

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
const _ids = ['old', 'week', 'day'];
const _last = MapMarker(kind: MarkerKind.lastSeen, lat: 1, lon: 2);

void main() {
  // Feature: followup-sighting-detail-panel, Property 3: Closing actions clear the selection
  // **Validates: Requirements 1.5, 3.5, 10.3**
  Glados2(any.intInRange(0, 3), any.intInRange(0, 2), _cfg).test(
      'SelectionCleared yields selectedId null and SelectionSource.none',
      (idx, via) async {
    final bloc = CaseMapBloc(clock: () => _now);
    bloc.add(Loaded(lastSeen: _last, sightings: _all));
    await Future<void>.delayed(Duration.zero);

    final id = _ids[idx];
    bloc.add(via == 0 ? MarkerSelected(id) : ListItemSelected(id));
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.selectedId, id);

    bloc.add(const SelectionCleared());
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.selectedId, isNull);
    expect(bloc.state.selectionSource, SelectionSource.none);

    // Clearing again with no selection stays cleared.
    bloc.add(const SelectionCleared());
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.selectedId, isNull);
    expect(bloc.state.selectionSource, SelectionSource.none);
    await bloc.close();
  });
}
