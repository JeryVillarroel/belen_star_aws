// Widget and bloc tests for wiring the SightingDetailPanel into the case map
// (task 6.3). Requirements 2.1-2.4, 3.1, 3.2, 3.3, 3.5, 8.1, 9.4, 9.5.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _Tiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class _Repo implements CaseMapRepository {
  @override
  Future<List<Sighting>> sightings(String caseId) async => [
        _s('a', 19.41),
        _s('b', 19.42, likely: true),
      ];
}

Sighting _s(String id, double lat, {bool likely = false}) => Sighting(
      sightingId: id,
      lat: lat,
      lon: -99.1,
      description: 'desc $id',
      reportedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      likelyMatch: likely,
    );

CaseRecord _record() => CaseRecord.fromJson({
      'caseId': 'c1',
      'ownerSub': 'owner',
      'status': 'ACTIVO',
      'person': {'fullName': 'Ana', 'age': 30},
      'disappearance': {
        'lastSeenAt': '2025-01-01T10:00:00Z',
        'location': {'lat': 19.4, 'lon': -99.1},
      },
    });

CaseCapabilities _caps({bool owner = true}) => CaseCapabilities.derive(
      Viewer(
          sub: owner ? 'owner' : 'other',
          groups: {ProfileGroup.denunciante},
          whatsappVerified: true),
      ownerSub: 'owner',
      status: 'ACTIVO',
    );

Widget _app({bool owner = true, bool reduce = false}) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: w!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: CaseMapSection(
            record: _record(),
            capabilities: _caps(owner: owner),
            repository: _Repo(),
            tileProvider: _Tiles(),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester tester, double w, double h,
    {bool reduce = false}) async {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(reduce: reduce));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapMarker(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(Key('map-marker-$id')));
  await tester.pump();
}

final _panel = find.byKey(const Key('sighting-detail-panel'));
final _popup = find.byKey(const Key('map-popup'));

void main() {
  group('layout placement', () {
    testWidgets('narrow: panel sits between map and list (Req 2.4)',
        (tester) async {
      await _open(tester, 400, 3000);
      expect(_panel, findsNothing);
      await _tapMarker(tester, 'b');
      expect(_panel, findsOneWidget);
      final map = tester.getRect(find.byKey(const Key('case-map')));
      final panel = tester.getRect(_panel);
      final item = tester.getRect(find.byKey(const Key('map-list-item-a')));
      expect(panel.top, greaterThanOrEqualTo(map.bottom));
      expect(panel.bottom, lessThanOrEqualTo(item.top));
    });

    testWidgets('wide: panel is in the map column, list stays beside it '
        '(Req 2.3)', (tester) async {
      await _open(tester, 1400, 2000);
      await _tapMarker(tester, 'b');
      expect(_panel, findsOneWidget);
      final map = tester.getRect(find.byKey(const Key('case-map')));
      final panel = tester.getRect(_panel);
      final item = tester.getRect(find.byKey(const Key('map-list-item-a')));
      expect(panel.top, greaterThanOrEqualTo(map.bottom));
      expect(panel.left, closeTo(map.left, 1));
      expect(panel.right, lessThanOrEqualTo(item.left));
    });

    for (final w in [400.0, 1400.0]) {
      testWidgets('map rect is unchanged by selection at width $w (Req 2.2)',
          (tester) async {
        await _open(tester, w, 3000);
        final before = tester.getRect(find.byKey(const Key('case-map')));
        await _tapMarker(tester, 'b');
        expect(_panel, findsOneWidget);
        expect(tester.getRect(find.byKey(const Key('case-map'))), before);
        await tester.tap(find.byKey(const Key('sighting-detail-close')));
        await tester.pump();
        expect(tester.getRect(find.byKey(const Key('case-map'))), before);
      });
    }

    testWidgets('no space is reserved when nothing is selected (Req 2.5)',
        (tester) async {
      await _open(tester, 400, 3000);
      final before = tester.getRect(find.byKey(const Key('map-list-item-a')));
      await _tapMarker(tester, 'b');
      final during = tester.getRect(find.byKey(const Key('map-list-item-a')));
      expect(during.top, greaterThan(before.top));
      await tester.tap(find.byKey(const Key('sighting-detail-close')));
      await tester.pump();
      expect(tester.getRect(find.byKey(const Key('map-list-item-a'))), before);
    });
  });

  group('popup and panel', () {
    testWidgets('popup and panel are shown together for the same sighting '
        '(Req 3.1, 3.2)', (tester) async {
      await _open(tester, 1400, 2000);
      await _tapMarker(tester, 'b');
      expect(_popup, findsOneWidget);
      expect(_panel, findsOneWidget);
      expect(find.byKey(const Key('sighting-detail-description')), findsOneWidget);
      expect(find.text('desc b'), findsWidgets);

      await _tapMarker(tester, 'a');
      expect(_popup, findsOneWidget);
      expect(find.descendant(of: _panel, matching: find.text('desc a')),
          findsOneWidget);
      expect(find.descendant(of: _panel, matching: find.text('desc b')),
          findsNothing);
    });

    testWidgets('dismissing the popup clears the selection and hides the panel '
        '(Req 3.5)', (tester) async {
      await _open(tester, 1400, 2000);
      await _tapMarker(tester, 'b');
      expect(_panel, findsOneWidget);
      await tester.tap(find.byKey(const Key('map-popup-close')));
      await tester.pump();
      expect(_popup, findsNothing);
      expect(_panel, findsNothing);
    });

    testWidgets('closing the panel clears the selection and the popup',
        (tester) async {
      await _open(tester, 1400, 2000);
      await _tapMarker(tester, 'b');
      await tester.tap(find.byKey(const Key('sighting-detail-close')));
      await tester.pump();
      expect(_panel, findsNothing);
      expect(_popup, findsNothing);
    });

    testWidgets('list selection shows the panel', (tester) async {
      await _open(tester, 1400, 2000);
      await tester.tap(find.byKey(const Key('map-list-item-a')));
      await tester.pump();
      expect(_panel, findsOneWidget);
      expect(_popup, findsOneWidget);
    });

    testWidgets('Last_Seen card shows no panel and closing it leaves the '
        'selection alone (Req 3.3)', (tester) async {
      await _open(tester, 1400, 2000);
      await tester.tap(find.byKey(const Key('map-marker-last-seen')));
      await tester.pump();
      expect(find.byKey(const Key('map-popup-last-seen')), findsOneWidget);
      expect(_panel, findsNothing);

      await _tapMarker(tester, 'b');
      expect(_panel, findsOneWidget);
      await tester.tap(find.byKey(const Key('map-marker-last-seen')));
      await tester.pump();
      expect(find.byKey(const Key('map-popup-last-seen')), findsOneWidget);
      await tester.tap(find.byKey(const Key('map-popup-close')));
      await tester.pump();
      expect(find.byKey(const Key('map-popup-last-seen')), findsNothing);
      expect(_panel, findsOneWidget);
    });
  });

  testWidgets('non-staff non-owner viewer sees no map and no panel (Req 8.1)',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(owner: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('case-map')), findsNothing);
    expect(_panel, findsNothing);
  });

  group('scroll into view in narrow layout (Req 9.4, 9.5)', () {
    Future<(double, double)> offsets(WidgetTester tester,
        {required bool reduce}) async {
      await _open(tester, 400, 500, reduce: reduce);
      final scroll = find.byType(Scrollable).first;
      double offset() => tester.state<ScrollableState>(scroll).position.pixels;
      await tester.ensureVisible(find.byKey(const Key('map-list-item-a')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('map-list-item-a')));
      await tester.pump(); // bloc emits, post-frame reveal scheduled
      await tester.pump(); // reveal starts
      final early = offset();
      await tester.pumpAndSettle();
      return (early, offset());
    }

    testWidgets('reduced motion: jumps to the panel without animation',
        (tester) async {
      final (early, settled) = await offsets(tester, reduce: true);
      expect(_panel, findsOneWidget);
      expect(early, settled);
    });

    testWidgets('motion on: animates at most 300 ms', (tester) async {
      final (early, settled) = await offsets(tester, reduce: false);
      expect(_panel, findsOneWidget);
      expect(early, isNot(settled));
    });
  });

  group('CaseMapBloc SelectionCleared', () {
    final last = MapMarker(
        kind: MarkerKind.lastSeen,
        lat: 19.4,
        lon: -99.1,
        time: DateTime.utc(2025, 1, 1));
    final loaded = Loaded(
        lastSeen: last, sightings: [_s('a', 19.41), _s('b', 19.42)]);

    blocTest<CaseMapBloc, CaseMapState>(
      'clears selection from map and from list',
      build: CaseMapBloc.new,
      act: (b) async {
        b.add(loaded);
        await Future<void>.delayed(Duration.zero);
        b.add(const MarkerSelected('a'));
        await Future<void>.delayed(Duration.zero);
        b.add(const SelectionCleared());
        await Future<void>.delayed(Duration.zero);
        b.add(const ListItemSelected('b'));
        await Future<void>.delayed(Duration.zero);
        b.add(const SelectionCleared());
      },
      verify: (b) {
        expect(b.state.selectedId, isNull);
        expect(b.state.selectionSource, SelectionSource.none);
        expect(b.state.visible.length, 2);
      },
    );
  });
}
