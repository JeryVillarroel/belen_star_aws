// Task 15.8: Home carousel facts on the real /home route (Req 20.8-20.12,
// 20.24), staff, reporter and public read-only modes, in light and dark.
import 'dart:convert';
import 'dart:typed_data';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/photo_metrics.dart';
import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/core/widgets/case_photo_box.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/pump_in_themes.dart';

final DateTime _seen1 = DateTime.utc(2024, 1, 1, 10);

String _b64(Map<String, Object?> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

Session _session(ProfileGroup group) {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id =
      '${_b64({'alg': 'none'})}.'
      '${_b64({
        'sub': 'sub-1',
        'cognito:groups': [group.claimName],
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
  return Session(
    idToken: id,
    accessToken: 'a',
    refreshToken: 'r',
    expiresAt: exp,
  );
}

CaseRecord _record(
  String id, {
  String status = 'ACTIVO',
  String address = 'Zona 1',
  int age = 9,
  int? likely,
}) => CaseRecord(
  caseId: id,
  ownerSub: 'sub-1',
  status: status,
  createdAt: DateTime.utc(2024, 1, id == 'case-1' ? 3 : 2),
  updatedAt: DateTime.utc(2024, 1, 3),
  likelyMatchCount: likely,
  data: CaseData(
    fullName: id == 'case-1' ? 'Luis Gomez' : 'Maria Lopez',
    age: age,
    gender: 'M',
    lastSeenAt: _seen1,
    lat: 14.6,
    lon: -90.5,
    address: address,
    clothing: 'Camisa',
    country: 'GT',
    contact: const ComplainantContact(
      fullName: 'Ana',
      phone: '+50255512345',
      email: 'a@example.com',
    ),
  ),
);

class _Backend implements HttpClientAdapter {
  final List<CaseRecord> records = [
    _record('case-1', likely: 2),
    _record('case-2', status: 'EN_INVESTIGACION', address: '   ', age: 14),
  ];

  Object _route(RequestOptions o) {
    final p = o.uri.path.replaceFirst(RegExp(r'^/prod'), '');
    if (p == '/users/me') {
      return {
        'userSub': 'sub-1',
        'fullName': 'Ana',
        'email': 'a@example.com',
        'phone': '+50255512345',
        'country': 'GT',
        'profile': 'Denunciante',
        'status': 'ACTIVE',
        'whatsappVerified': true,
      };
    }
    if (p == '/public/cases') {
      return {
        'items': [
          {
            'caseId': 'case-1',
            'fullName': 'Luis Gomez',
            'age': 9,
            'lastSeenAddress': 'Zona 1',
            'status': 'ACTIVO',
            'lastSeenAt': '2024-01-01T10:00:00Z',
            'country': 'GT',
          },
          {
            'caseId': 'case-2',
            'fullName': 'Maria Lopez',
            'age': 14,
            'status': 'EN_INVESTIGACION',
            'country': 'GT',
          },
        ],
      };
    }
    if (p == '/cases') {
      final s = o.uri.queryParameters['status'];
      return {
        'items': [
          for (final r in records)
            if (s == null || r.status == s) r.toJson(),
        ],
      };
    }
    if (p == '/public/info-content') {
      return {
        'contacts': <Object?>[],
        'config': <String, Object?>{},
        'sources': <Object?>[],
      };
    }
    return <String, Object?>{};
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(jsonEncode(_route(options)), 200, headers: {
    Headers.contentTypeHeader: ['application/json'],
  });

  @override
  void close({bool force = false}) {}
}

class _NoLocation implements LocationProvider {
  @override
  Future<GeoPoint?> current() async => null;
}

Future<void> _flush(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

GoRouter _router(WidgetTester t) =>
    GoRouter.of(t.element(find.byType(Scaffold).first));

String _path(WidgetTester t) =>
    _router(t).routerDelegate.currentConfiguration.uri.path;

Future<void> _pumpHome(
  WidgetTester t,
  ThemeMode mode,
  ProfileGroup group, {
  double scale = 1.0,
}) async {
  t.view.physicalSize = const Size(1280, 2400);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.platformBrightnessTestValue = mode == ThemeMode.dark
      ? Brightness.light
      : Brightness.dark;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final deps = AppDependencies.create(
    store: InMemoryKeyValueStore({
      'bs.locale': 'es',
      'bs.themeMode': ThemeModeCodec.encode(mode),
      SessionStore.storageKey: jsonEncode(_session(group).toJson()),
    }),
    adapter: _Backend(),
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await _flush(t);
  addTearDown(() async => t.pumpWidget(const SizedBox.shrink()));
  _router(t).go('/home');
  await _flush(t);
}

/// Asserts the facts of `case-1` (all data) and `case-2` (no address) and the
/// layout rules of Req 20.8-20.10.
void _expectFacts(WidgetTester t, {required bool hasDate2}) {
  expect(find.text('Luis Gomez'), findsOneWidget);
  expect(find.text('9 años'), findsOneWidget);
  expect(find.byTooltip(utcIsoString(_seen1)), findsNWidgets(hasDate2 ? 2 : 1));
  expect(find.textContaining('Zona 1'), findsOneWidget);
  expect(find.byKey(const Key('home-status-case-1')), findsOneWidget);
  expect(find.byType(StatusBadge), findsWidgets);

  // Under the photo, photo 3:4 contain.
  final card = find.ancestor(
    of: find.text('Luis Gomez'),
    matching: find.byType(Column),
  );
  expect(card, findsWidgets);
  final photo = find
      .descendant(
        of: find.ancestor(
          of: find.text('Luis Gomez'),
          matching: find.byType(SingleChildScrollView),
        ),
        matching: find.byType(CasePhoto),
      )
      .first;
  final photoRect = t.getRect(photo);
  expect(photoRect.height / photoRect.width, closeTo(kPortalPhotoAspect, .01));
  expect(t.widget<CasePhoto>(photo).fit, BoxFit.contain);
  expect(
    t.getTopLeft(find.text('Luis Gomez')).dy,
    greaterThanOrEqualTo(photoRect.bottom),
  );

  // case-2: blank address omitted, age shown, badge directly after age.
  expect(find.text('Maria Lopez'), findsOneWidget);
  expect(find.text('14 años'), findsOneWidget);
  expect(find.byKey(const Key('home-status-case-2')), findsOneWidget);
  // Nothing sits between the last fact line and the badge besides the 8 px
  // spacer. Case 2 has no address; it has a date only for records.
  final lastLine2 = hasDate2
      ? find.textContaining('Visto por').last
      : find.text('14 años');
  final gap2 =
      t.getTopLeft(find.byKey(const Key('home-status-case-2'))).dy -
      t.getBottomLeft(lastLine2).dy;
  final gap1 =
      t.getTopLeft(find.byKey(const Key('home-status-case-1'))).dy -
      t.getBottomLeft(find.textContaining('Zona 1')).dy;
  expect(gap1, closeTo(8, 1.0));
  expect(gap2, closeTo(8, 1.0), reason: 'omitted address leaves a gap');
}

void main() {
  group('Home route cards', () {
    for (final theme in ThemeCase.values) {
      for (final scale in <double>[1.0, 2.0]) {
        final suffix = '(${theme.name}, scale $scale)';

        testWidgets('staff shows facts, likely match, no report button $suffix',
            (t) async {
          await _pumpHome(t, theme.mode, ProfileGroup.policia, scale: scale);
          expect(t.takeException(), isNull);
          if (scale == 1.0) _expectFacts(t, hasDate2: true);
          expect(find.text('Luis Gomez'), findsOneWidget);
          expect(
            find.byKey(const Key('home-likely-match-case-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('home-likely-match-case-2')),
            findsNothing,
          );
          expect(find.byKey(const Key('home-report-sighting-case-1')),
              findsNothing);
        });

        testWidgets('reporter shows facts and report button $suffix',
            (t) async {
          await _pumpHome(t, theme.mode, ProfileGroup.reportador, scale: scale);
          expect(t.takeException(), isNull);
          if (scale == 1.0) _expectFacts(t, hasDate2: true);
          expect(find.text('Luis Gomez'), findsOneWidget);
          expect(
            find.byKey(const Key('home-report-sighting-case-1')),
            findsOneWidget,
          );
          expect(find.byKey(const Key('home-likely-match-case-1')),
              findsNothing);
        });

        testWidgets('public read-only shows the same facts $suffix',
            (t) async {
          await _pumpHome(t, theme.mode, ProfileGroup.denunciante,
              scale: scale);
          await t.tap(find.byKey(const Key('home-scope-all')));
          await _flush(t);
          expect(t.takeException(), isNull);
          if (scale == 1.0) _expectFacts(t, hasDate2: false);
          expect(find.text('Luis Gomez'), findsOneWidget);
          expect(find.byKey(const Key('home-report-sighting-case-1')),
              findsNothing);
          expect(find.byKey(const Key('home-likely-match-case-1')),
              findsNothing);
        });
      }
    }

    testWidgets('card tap opens the case detail (staff)', (t) async {
      await _pumpHome(t, ThemeMode.light, ProfileGroup.policia);
      await t.tap(find.text('Luis Gomez'), warnIfMissed: false);
      await _flush(t);
      expect(_path(t), '/cases/case-1');
    });

    testWidgets('report button opens the new sighting form (reporter)',
        (t) async {
      await _pumpHome(t, ThemeMode.dark, ProfileGroup.reportador);
      await t.tap(find.byKey(const Key('home-report-sighting-case-1')));
      await _flush(t);
      expect(_path(t), '/cases/case-1/sightings/new');
    });

    testWidgets('public card tap opens the public detail', (t) async {
      await _pumpHome(t, ThemeMode.light, ProfileGroup.denunciante);
      await t.tap(find.byKey(const Key('home-scope-all')));
      await _flush(t);
      await t.tap(find.text('Luis Gomez'), warnIfMissed: false);
      await _flush(t);
      expect(_path(t), '/cases/public/case-1');
    });
  });

  group('HomeCardItem mapping', () {
    test('fromRecord maps age, last seen time and address', () {
      final i = HomeCardItem.fromRecord(_record('case-1', likely: 2));
      expect(i.age, 9);
      expect(i.lastSeenAt, _seen1);
      expect(i.lastSeenAddress, 'Zona 1');
      expect(i.likelyMatchCount, 2);
      expect(i.isPublicReadOnly, isFalse);
    });

    for (final blank in ['', '   ', '\n\t']) {
      test('fromRecord maps blank address ${jsonEncode(blank)} to null', () {
        expect(
          HomeCardItem.fromRecord(_record('case-1', address: blank))
              .lastSeenAddress,
          isNull,
        );
      });
    }

    test('fromPublic keeps null age, time and address', () {
      final i = HomeCardItem.fromPublic(
        const PublicCase(caseId: 'c', fullName: 'N', status: 'ACTIVO'),
      );
      expect(i.age, isNull);
      expect(i.lastSeenAt, isNull);
      expect(i.lastSeenAddress, isNull);
      expect(i.isPublicReadOnly, isTrue);
      expect(i.likelyMatchCount, isNull);
    });
  });
}
