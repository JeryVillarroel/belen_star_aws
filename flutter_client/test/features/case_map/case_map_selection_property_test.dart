import 'package:glados/glados.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';

final _now = DateTime.utc(2025, 1, 10, 12);
final _cfg = ExploreConfig(numRuns: 100);
const _last = MapMarker(kind: MarkerKind.lastSeen, lat: 1, lon: 2);

const _filters = [
  SightingFilter(),
  SightingFilter(kind: FilterKind.last24h),
  SightingFilter(kind: FilterKind.last7d),
];

/// Sightings with distinct ids and varied ages (hours ago) and fields.
List<Sighting> _sightings(List<int> hoursAgo) => [
      for (var i = 0; i < hoursAgo.length; i++)
        Sighting(
          sightingId: 's$i',
          lat: 10.0 + i,
          lon: 20.0 - i,
          description: 'description $i',
          reportedAt: _now.subtract(Duration(hours: hoursAgo[i])),
          likelyMatch: i.isEven,
        ),
    ];

final _hoursList = any.list(any.intInRange(0, 300));

/// What the detail panel receives: the sighting matching `selectedId`, shown
/// only when it is a member of `visible` (Req 1.3, 1.6).
Sighting? _panelSighting(CaseMapState s) {
  for (final x in s.visible) {
    if (x.sightingId == s.selectedId) return x;
  }
  return null;
}

Future<CaseMapBloc> _loaded(List<Sighting> all, SightingFilter f) async {
  final bloc = CaseMapBloc(clock: () => _now);
  bloc.add(FilterChanged(f));
  bloc.add(Loaded(lastSeen: _last, sightings: all));
  await Future<void>.delayed(Duration.zero);
  return bloc;
}

void main() {
  // Feature: followup-sighting-detail-panel, Property 1: Panel shows the selected sighting regardless of selection source
  // **Validates: Requirements 1.1, 1.2, 10.1**
  Glados3(_hoursList, any.intInRange(0, 3), any.intInRange(0, 1000), _cfg).test(
      'panel shows exactly the selected sighting for marker and list selection',
      (hours, fIdx, pick) async {
    final bloc = await _loaded(_sightings(hours), _filters[fIdx]);
    final visible = bloc.state.visible;
    if (visible.isEmpty) {
      await bloc.close();
      return;
    }
    final target = visible[pick % visible.length];
    for (final useMarker in [true, false]) {
      bloc.add(const SelectionCleared());
      bloc.add(useMarker
          ? MarkerSelected(target.sightingId)
          : ListItemSelected(target.sightingId));
      await Future<void>.delayed(Duration.zero);
      final shown = _panelSighting(bloc.state);
      expect(shown?.sightingId, target.sightingId);
      expect(shown, equals(target));
    }
    await bloc.close();
  });

  // Feature: followup-sighting-detail-panel, Property 2: Panel visibility mirrors selection membership
  // **Validates: Requirements 1.3, 1.6**
  Glados2(_hoursList, any.list(any.intInRange(0, 12)), _cfg).test(
      'panel is shown iff selectedId is the id of a visible sighting',
      (hours, ops) async {
    final all = _sightings(hours);
    final bloc = await _loaded(all, _filters[0]);
    final ids = [for (final s in all) s.sightingId, 'ghost'];
    for (final op in ops) {
      if (op < 4) {
        bloc.add(MarkerSelected(ids[op % ids.length]));
      } else if (op < 8) {
        bloc.add(ListItemSelected(ids[(op - 4) % ids.length]));
      } else if (op < 11) {
        bloc.add(FilterChanged(_filters[op - 8]));
      } else {
        bloc.add(const SelectionCleared());
      }
      await Future<void>.delayed(Duration.zero);
      final st = bloc.state;
      final member = st.selectedId != null &&
          st.visible.any((x) => x.sightingId == st.selectedId);
      expect(_panelSighting(st) != null, member);
      if (st.selectedId != null) expect(member, isTrue);
    }
    await bloc.close();
  });

  // Feature: followup-sighting-detail-panel, Property 4: Replacing the selection shows only the new sighting
  // **Validates: Requirements 1.4, 3.2, 10.4**
  Glados3(_hoursList, any.intInRange(0, 1000), any.intInRange(1, 1000), _cfg)
      .test('selecting A then B leaves the panel and popup on B only',
          (hours, a, offset) async {
    final bloc = await _loaded(_sightings(hours), _filters[0]);
    final visible = bloc.state.visible;
    if (visible.length < 2) {
      await bloc.close();
      return;
    }
    final ia = a % visible.length;
    final ib = (ia + 1 + offset % (visible.length - 1)) % visible.length;
    final sa = visible[ia];
    final sb = visible[ib];
    expect(sa.sightingId, isNot(sb.sightingId));

    bloc.add(MarkerSelected(sa.sightingId));
    await Future<void>.delayed(Duration.zero);
    expect(_panelSighting(bloc.state), sa);
    bloc.add(ListItemSelected(sb.sightingId));
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state.selectedId, sb.sightingId);
    expect(_panelSighting(bloc.state), sb);
    expect(_panelSighting(bloc.state)?.sightingId, isNot(sa.sightingId));
    await bloc.close();
  });

  // Feature: followup-sighting-detail-panel, Property 20: Selection round trip leaves map state unchanged except camera
  // **Validates: Requirements 10.6**
  Glados3(_hoursList, any.intInRange(0, 3), any.intInRange(0, 1000), _cfg).test(
      'select then SelectionCleared restores the original CaseMapState',
      (hours, fIdx, pick) async {
    final bloc = await _loaded(_sightings(hours), _filters[fIdx]);
    final original = bloc.state;
    if (original.visible.isEmpty) {
      await bloc.close();
      return;
    }
    final target = original.visible[pick % original.visible.length];
    for (final useMarker in [true, false]) {
      bloc.add(useMarker
          ? MarkerSelected(target.sightingId)
          : ListItemSelected(target.sightingId));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.selectedId, target.sightingId);
      bloc.add(const SelectionCleared());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state, equals(original));
    }
    await bloc.close();
  });
}
