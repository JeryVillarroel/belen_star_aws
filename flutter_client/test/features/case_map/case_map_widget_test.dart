// Widget tests for the Case_Map (task 14.9).
// Requirements 9.22, 9.24, 9.26, 9.27 (plus 9.28, 9.29 for markers).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/case_map/presentation/case_map_markers.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/features/case_map/presentation/case_map_view.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Serves a transparent PNG for every tile, so no network is used.
class _OkTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

/// Fails every tile load, like an unreachable Tile_Provider.
class _FailingTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      const _FailingImage();
}

class _FailingImage extends ImageProvider<_FailingImage> {
  const _FailingImage();

  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          _FailingImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
          Future<ImageInfo>.error(Exception('tile unavailable')));
}

class _Repo implements CaseMapRepository {
  @override
  Future<List<Sighting>> sightings(String caseId) async => [
        Sighting(
          sightingId: 'a',
          lat: 19.41,
          lon: -99.1,
          description: 'desc a',
          reportedAt:
              DateTime.now().toUtc().subtract(const Duration(hours: 1)),
          likelyMatch: false,
        ),
      ];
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

final _caps = CaseCapabilities.derive(
  const Viewer(
      sub: 'owner',
      groups: {ProfileGroup.denunciante},
      whatsappVerified: true),
  ownerSub: 'owner',
  status: 'ACTIVO',
);

final _okTiles = _OkTiles();

Widget _app({ThemeMode mode = ThemeMode.light, TileProvider? tiles}) =>
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      themeMode: mode,
      // The tile switch is measured from the brightness change itself.
      themeAnimationDuration: Duration.zero,
      theme: ThemeData(brightness: Brightness.light),
      darkTheme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: SingleChildScrollView(
          child: CaseMapSection(
              record: _record(),
              capabilities: _caps,
              repository: _Repo(),
              tileProvider: tiles ?? _okTiles),
        ),
      ),
    );

void _size(WidgetTester tester, double w, [double h = 1600]) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _load(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

String _tileTemplate(WidgetTester tester) =>
    tester.widget<TileLayer>(find.byType(TileLayer)).urlTemplate!;

void main() {
  group('tile style by theme (Req 9.22)', () {
    testWidgets('light theme uses the light template', (tester) async {
      _size(tester, 800);
      await tester.pumpWidget(_app());
      await _load(tester);
      expect(_tileTemplate(tester), AppConfig.tileUrlLight);
    });

    testWidgets('dark theme uses the dark template', (tester) async {
      _size(tester, 800);
      await tester.pumpWidget(_app(mode: ThemeMode.dark));
      await _load(tester);
      expect(_tileTemplate(tester), AppConfig.tileUrlDark);
    });

    testWidgets('theme switch completes within 300 ms', (tester) async {
      _size(tester, 800);
      await tester.pumpWidget(_app());
      await _load(tester);
      await tester.pumpWidget(_app(mode: ThemeMode.dark));
      await tester.pump();
      // Mid-switch both layers cross-fade.
      expect(find.byType(TileLayer), findsNWidgets(2));
      expect(kTileSwitchDuration.inMilliseconds, lessThanOrEqualTo(300));

      // At 300 ms the dark layer is fully shown and the light one is gone
      // or fully transparent.
      await tester.pump(kTileSwitchDuration);
      double opacityOf(String template) {
        final layer = find.byWidgetPredicate(
            (w) => w is TileLayer && w.urlTemplate == template);
        if (layer.evaluate().isEmpty) return 0;
        return tester
            .widget<FadeTransition>(find
                .ancestor(of: layer, matching: find.byType(FadeTransition))
                .first)
            .opacity
            .value;
      }

      expect(opacityOf(AppConfig.tileUrlDark), 1.0);
      expect(opacityOf(AppConfig.tileUrlLight), 0.0);

      // The outgoing layer is removed on the next frame.
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(TileLayer), findsOneWidget);
      expect(_tileTemplate(tester), AppConfig.tileUrlDark);
    });
  });

  group('attribution and tile failure (Req 9.24, 9.26)', () {
    testWidgets('attribution is visible at start', (tester) async {
      _size(tester, 800);
      await tester.pumpWidget(_app());
      await _load(tester);
      expect(find.byKey(const Key('map-attribution-text')), findsOneWidget);
      expect(find.text(AppConfig.tileAttribution), findsWidgets);
    });

    testWidgets('tile failure shows banner and the list stays usable',
        (tester) async {
      _size(tester, 800);
      await tester.pumpWidget(_app(tiles: _FailingTiles()));
      await _load(tester);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('map-tiles-banner')), findsOneWidget);
      expect(find.byKey(const Key('map-attribution-text')), findsOneWidget);
      expect(find.byKey(const Key('map-list-item-a')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('map-list-item-a')));
      await tester.tap(find.byKey(const Key('map-list-item-a')));
      await tester.pump();
      expect(find.byKey(const Key('map-popup')), findsOneWidget);
    });
  });

  group('layout placement per Breakpoint (Req 9.27)', () {
    Future<(Rect, Rect)> rects(WidgetTester tester, double w) async {
      _size(tester, w, 2000);
      await tester.pumpWidget(_app());
      await _load(tester);
      return (
        tester.getRect(find.byKey(const Key('case-map'))),
        tester.getRect(find.byKey(const Key('map-list-item-a'))),
      );
    }

    for (final w in [400.0, 700.0]) {
      testWidgets('map above the list at width $w (${Breakpoint.of(w).name})',
          (tester) async {
        final (map, item) = await rects(tester, w);
        expect(map.bottom, lessThanOrEqualTo(item.top));
      });
    }

    testWidgets('map beside the list at expanded width', (tester) async {
      final w = Breakpoint.expandedMin;
      expect(Breakpoint.of(w), Breakpoint.expanded);
      final (map, item) = await rects(tester, w + 200);
      expect(map.right, lessThanOrEqualTo(item.left));
      expect(item.top, lessThan(map.bottom));
    });

    for (final w in [400.0, 700.0, 1400.0]) {
      testWidgets('map is at least 280 px high at width $w', (tester) async {
        final (map, _) = await rects(tester, w);
        expect(map.height, greaterThanOrEqualTo(kMapMinHeight));
        expect(kMapMinHeight, 280);
      });
    }
  });

  group('keyboard and semantics (Req 9.28, 9.29)', () {
    testWidgets('marker takes keyboard focus, activates with Enter and has a label',
        (tester) async {
      _size(tester, 800);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app());
      await _load(tester);

      final marker = find.byKey(const Key('map-marker-a'));
      final semantics = tester.getSemantics(marker);
      expect(semantics.label, isNotEmpty);
      expect(semantics.flagsCollection.isButton, isTrue);

      // Tab until the marker holds the primary focus.
      bool focused() =>
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<MapMarkerButton>()
              ?.key ==
          const Key('map-marker-a');
      for (var i = 0; i < 40 && !focused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byKey(const Key('map-popup')), findsOneWidget);
      handle.dispose();
    });
  });
}






