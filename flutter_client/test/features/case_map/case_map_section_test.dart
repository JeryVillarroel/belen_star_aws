import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _Repo implements CaseMapRepository {
  _Repo(this.result);
  final Object result;

  @override
  Future<List<Sighting>> sightings(String caseId) async {
    final r = result;
    if (r is Failure) throw r;
    return r as List<Sighting>;
  }
}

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

Sighting _s(String id, double lat, {bool likely = false}) => Sighting(
      sightingId: id,
      lat: lat,
      lon: -99.1,
      description: 'desc $id',
      reportedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      likelyMatch: likely,
    );

Widget _app(CaseCapabilities caps, CaseMapRepository repo) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: CaseMapSection(
              record: _record(), capabilities: caps, repository: repo),
        ),
      ),
    );

CaseCapabilities _caps({required bool owner}) => CaseCapabilities.derive(
      Viewer(
          sub: owner ? 'owner' : 'other',
          groups: {ProfileGroup.denunciante},
          whatsappVerified: true),
      ownerSub: 'owner',
      status: 'ACTIVO',
    );

void main() {
  testWidgets('owner sees markers, list, and popup on selection',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_caps(owner: true),
        _Repo([_s('a', 19.41), _s('b', 19.42, likely: true)])));
    expect(find.byKey(const Key('map-skeleton')), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('map-marker-last-seen')), findsOneWidget);
    expect(find.byKey(const Key('map-marker-a')), findsOneWidget);
    expect(find.byKey(const Key('map-list-item-b')), findsOneWidget);
    expect(find.byKey(const Key('map-attribution-text')), findsOneWidget);

    await tester.tap(find.byKey(const Key('map-marker-b')));
    await tester.pump();
    expect(find.byKey(const Key('map-popup')), findsOneWidget);
    expect(find.text('Score not available'), findsWidgets);
  });

  testWidgets('empty sightings shows the empty state', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_caps(owner: true), _Repo(<Sighting>[])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('map-empty')), findsOneWidget);
    expect(find.byKey(const Key('map-marker-last-seen')), findsOneWidget);
  });

  testWidgets('403 hides the map and shows not-available', (tester) async {
    await tester.pumpWidget(_app(_caps(owner: true),
        _Repo(const ForbiddenFailure(message: 'x'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('map-not-available')), findsOneWidget);
    expect(find.byKey(const Key('case-map')), findsNothing);
  });

  testWidgets('non-owner non-staff sees nothing', (tester) async {
    await tester.pumpWidget(_app(_caps(owner: false), _Repo(<Sighting>[])));
    await tester.pump();
    expect(find.byKey(const Key('case-map')), findsNothing);
    expect(find.byKey(const Key('map-skeleton')), findsNothing);
  });
}
