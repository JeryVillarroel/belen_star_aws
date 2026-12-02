import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart' as ft;
import 'package:glados/glados.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/routing/guards.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/routing/route_kind_classification.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/case_map/presentation/case_map_view.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';

/// Serves one public case on `GET /public/cases`; everything else is empty.
class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final Object body = options.uri.path.endsWith('/public/cases')
        ? <Object?>[
            <String, Object?>{'caseId': 'c1', 'fullName': 'Ana Perez', 'country': 'US'},
          ]
        : <String, Object?>{};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _NoLocation implements LocationProvider {
  @override
  Future<GeoPoint?> current() async => null;
}

/// Concrete location of [kind], filling the `:id` placeholder.
String _locationOf(RouteKind kind) =>
    routeTemplates[kind]!.replaceAll(':id', 'c1');

void _expectNoMap(ft.WidgetTester t, String reason) {
  ft.expect(ft.find.byType(FlutterMap), ft.findsNothing, reason: reason);
  ft.expect(ft.find.byType(CaseMapView), ft.findsNothing, reason: reason);
}

Future<GoRouter> _pumpAnonymousApp(ft.WidgetTester t, {String locale = 'en'}) async {
  t.view.physicalSize = const Size(1400, 900);
  t.view.devicePixelRatio = 1;
  ft.addTearDown(t.view.reset);
  final deps = AppDependencies.create(
    store: InMemoryKeyValueStore({'bs.locale': locale}),
    adapter: _FakeAdapter(),
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await t.pumpAndSettle();
  ft.addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
  return GoRouter.of(t.element(ft.find.byType(Scaffold).first));
}

void main() {
  final List<RouteKind> publicKinds = [
    for (final RouteKind k in RouteKind.values)
      if (isPublicPageRouteKind(k)) k,
  ];

  // Feature: flutter-ui-ux-redesign, Property 3: No Public_Page route ever renders a map widget
  // **Validates: Requirements 6.3, 8.14, 18.2**
  group('Property 3 classification', () {
    Glados(any.choose(RouteKind.values), ExploreConfig(numRuns: 200)).test(
        'Feature: flutter-ui-ux-redesign, Property 3: isPublicPageRouteKind agrees with publicRoutes',
        (RouteKind kind) {
      expect(isPublicPageRouteKind(kind), publicRoutes.contains(kind));
      expect(isPublicPageRouteKind(kind), isPublicRoute(kind));
    });

    test('public set is non-empty and equals publicRoutes', () {
      expect(publicKinds, isNotEmpty);
      expect(publicKinds.toSet(), publicRoutes);
    });
  });

  // Feature: flutter-ui-ux-redesign, Property 3: No Public_Page route ever renders a map widget
  // **Validates: Requirements 6.3, 8.14, 18.2**
  ft.testWidgets(
      'Feature: flutter-ui-ux-redesign, Property 3: no public page renders a map widget',
      (ft.WidgetTester t) async {
    final Random r = Random(3);
    ft.addTearDown(t.view.reset);
    // 8 passes over the 16 public kinds = 128 iterations, each with a random
    // viewport width, locale and a shuffled visiting order. A fresh app is
    // mounted per iteration: resizing a mounted shell across the medium
    // breakpoint trips an IntrinsicHeight/LayoutBuilder assertion (see the
    // task report), which is unrelated to this property.
    for (int pass = 0; pass < 8; pass++) {
      final List<RouteKind> order = [...publicKinds]..shuffle(r);
      for (final RouteKind kind in order) {
        final double width = 320 + r.nextDouble() * (2560 - 320);
        final String locale = r.nextBool() ? 'es' : 'en';
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 900);
        final deps = AppDependencies.create(
          store: InMemoryKeyValueStore({'bs.locale': locale}),
          adapter: _FakeAdapter(),
          browserMetadata: FakeBrowserMetadata(),
          locationProvider: _NoLocation(),
          logEnabled: false,
        );
        await t.pumpWidget(App(dependencies: deps));
        await t.pumpAndSettle();
        GoRouter.of(t.element(ft.find.byType(Scaffold).first))
            .go(_locationOf(kind));
        await t.pumpAndSettle();
        final String reason =
            'pass=$pass kind=${kind.name} width=$width locale=$locale';
        ft.expect(t.takeException(), ft.isNull, reason: reason);
        _expectNoMap(t, reason);
        await t.pumpWidget(const SizedBox.shrink());
      }
    }
  });

  // Requirement 18.2: Portal and public case detail render no map.
  ft.group('Portal and public case detail', () {
    ft.testWidgets('Portal renders no map widget', (ft.WidgetTester t) async {
      await _pumpAnonymousApp(t);
      ft.expect(ft.find.text('Ana Perez'), ft.findsWidgets);
      _expectNoMap(t, 'portal');
    });

    ft.testWidgets('public case detail renders no map widget',
        (ft.WidgetTester t) async {
      final GoRouter router = await _pumpAnonymousApp(t);
      router.go('/cases/public/c1');
      await t.pumpAndSettle();
      ft.expect(ft.find.byKey(const Key('portal-report-sighting')), ft.findsOneWidget);
      _expectNoMap(t, 'public case detail');
    });
  });
}
