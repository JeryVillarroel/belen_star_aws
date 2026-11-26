import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:belen_star/features/case_map/bloc/map_math.dart';

final DateTime now = DateTime.utc(2025, 1, 10, 12);

Sighting s(String id, Duration ago, {bool likely = false}) => Sighting(
      sightingId: id,
      lat: 10,
      lon: 20,
      description: 'd',
      reportedAt: now.subtract(ago),
      likelyMatch: likely,
    );

const MapMarker last =
    MapMarker(kind: MarkerKind.lastSeen, lat: 1, lon: 2);

void main() {
  final all = [
    s('old', const Duration(days: 10)),
    s('week', const Duration(days: 3)),
    s('day', const Duration(hours: 2), likely: true),
  ];

  group('MapMath', () {
    test('empty gives null, single is degenerate, many contain all', () {
      expect(MapMath.boundsOf(const []), isNull);
      final one = MapMath.boundsOf([const LatLng(1, 2)])!;
      expect(MapMath.isSinglePoint(one), isTrue);
      final b = MapMath.boundsOf([const LatLng(1, 2), const LatLng(5, -3)])!;
      expect(b.south, 1);
      expect(b.north, 5);
      expect(b.west, -3);
      expect(b.east, 2);
      expect(MapMath.isSinglePoint(b), isFalse);
    });
  });

  group('filter', () {
    List<String> ids(SightingFilter f) =>
        filterSightings(all, f, now: now).map((e) => e.sightingId).toList();
    test('all, 24h, 7d', () {
      expect(ids(const SightingFilter()), ['old', 'week', 'day']);
      expect(ids(const SightingFilter(kind: FilterKind.last24h)), ['day']);
      expect(ids(const SightingFilter(kind: FilterKind.last7d)),
          ['week', 'day']);
    });
    test('custom range is inclusive', () {
      final f = SightingFilter(
        kind: FilterKind.custom,
        from: now.subtract(const Duration(days: 3)),
        to: now.subtract(const Duration(days: 3)),
      );
      expect(ids(f), ['week']);
    });
  });

  group('path and style', () {
    test('ascending order with numbers and last seen first', () {
      final m = pathMarkers(last, all);
      expect(m.first.kind, MarkerKind.lastSeen);
      expect([for (final x in m.skip(1)) x.sightingId],
          ['old', 'week', 'day']);
      expect([for (final x in m.skip(1)) x.order], [1, 2, 3]);
    });
    test('marker styles', () {
      final plain = markerStyleFor(sightingMarkers([all[0]]).first);
      expect(plain.colorValue, 0xFFFFD100);
      expect(plain.badge, isFalse);
      final likely =
          markerStyleFor(sightingMarkers([all[2]]).first, showPath: true);
      expect(likely.colorValue, 0xFFFFD100);
      expect(likely.badge, isTrue);
      expect(likely.size, greaterThan(plain.size));
      expect(likely.orderNumber, 1);
      final pin = markerStyleFor(last);
      expect(pin.isPin, isTrue);
      expect(pin.colorValue, isNull);
    });
    test('semantic label has type, time, coordinates', () {
      final l = markerSemanticLabel(
        typeLabel: 'Avistamiento',
        lat: 1.5,
        lon: -2.25,
        time: DateTime.utc(2025, 1, 2, 3, 4),
        offset: Duration.zero,
      );
      expect(l, 'Avistamiento, 2025-01-02 03:04, 1.50000, -2.25000');
    });
  });

  group('CaseMapBloc', () {
    CaseMapBloc build() => CaseMapBloc(clock: () => now);

    blocTest<CaseMapBloc, CaseMapState>(
      'loads, selects from map, filters out selection, resets, tiles fail',
      build: build,
      act: (b) async {
        b.add(Loaded(lastSeen: last, sightings: all));
        b.add(const MarkerSelected('old'));
        b.add(const FilterChanged(SightingFilter(kind: FilterKind.last24h)));
        b.add(const ListItemSelected('day'));
        b.add(const PathToggled());
        b.add(const ResetView());
        b.add(const TilesFailed());
      },
      verify: (b) {
        final st = b.state;
        expect(st.status, CaseMapStatus.ready);
        expect(st.visible.map((e) => e.sightingId), ['day']);
        expect(st.selectedId, 'day');
        expect(st.selectionSource, SelectionSource.list);
        expect(st.showPath, isTrue);
        expect(st.path.length, 2);
        expect(st.resetCount, 1);
        expect(st.tilesFailed, isTrue);
      },
    );

    blocTest<CaseMapBloc, CaseMapState>(
      'filter clears hidden selection; empty case flagged',
      build: build,
      act: (b) {
        b.add(Loaded(lastSeen: last, sightings: all));
        b.add(const MarkerSelected('old'));
        b.add(const FilterChanged(SightingFilter(kind: FilterKind.last24h)));
      },
      verify: (b) => expect(b.state.selectedId, isNull),
    );

    test('no sightings is empty', () async {
      final b = build()..add(const Loaded(lastSeen: last, sightings: []));
      await b.stream.firstWhere((s) => s.status == CaseMapStatus.ready);
      expect(b.state.isEmpty, isTrue);
      await b.close();
    });
  });
}
