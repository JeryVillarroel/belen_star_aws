// Theme switch at runtime must not lose UI state (Req 19.2, 19.3, 19.12).
//
// Mounts the real App and cycles light -> dark -> system (platform dark, then
// flipped to light) -> light through the real SettingsCubit. After each step
// the route, typed text, Portal country, Case_Map selection, scroll offset and
// the identity of the State objects must be unchanged.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/app_wiring/app_shell.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/auth/presentation/login_screen.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/presentation/case_follow_up_screen.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/features/case_map/presentation/case_map_sighting_list.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final path = options.uri.path;
    final Object body;
    if (path.endsWith('/users/me')) {
      body = <String, Object?>{
        'userSub': 'sub-1',
        'fullName': 'Ana',
        'email': 'ana@example.com',
        'phone': '+50255512345',
        'country': 'GT',
        'profile': 'Denunciante',
        'status': 'ACTIVE',
        'whatsappVerified': true,
      };
    } else if (path.endsWith('/public/cases')) {
      body = <Object?>[
        for (var i = 0; i < 6; i++)
          {
            'caseId': 'bo-$i',
            'fullName': 'Persona $i',
            'country': 'BO',
            'status': 'ACTIVO',
          },
        {'caseId': 'us-1', 'fullName': 'Person', 'country': 'US'},
      ];
    } else if (path.endsWith('/sightings')) {
      final at = DateTime.now().toUtc().subtract(const Duration(hours: 1));
      body = <Object?>[
        for (final id in ['a', 'b', 'c'])
          {
            'sightingId': id,
            'lat': 19.41 + id.codeUnitAt(0) * 0.0001,
            'lon': -99.1,
            'description': 'desc $id',
            'reportedAt': at.toIso8601String(),
          },
      ];
    } else if (path.endsWith('/cases/c1')) {
      body = <String, Object?>{
        'caseId': 'c1',
        'ownerSub': 'sub-1',
        'status': 'ACTIVO',
        'person': {'fullName': 'Ana', 'age': 30},
        'disappearance': {
          'lastSeenAt': '2025-01-01T10:00:00Z',
          'location': {'lat': 19.4, 'lon': -99.1},
        },
      };
    } else {
      body = <Object?>[];
    }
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

String _b64(Map<String, Object?> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

Session _session() {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id = '${_b64({'alg': 'none'})}.'
      '${_b64({
        'sub': 'sub-1',
        'cognito:groups': [ProfileGroup.denunciante.claimName],
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
  return Session(
      idToken: id, accessToken: 'a', refreshToken: 'r', expiresAt: exp);
}

Future<void> _pump(WidgetTester t, {bool signedIn = false}) async {
  t.view.physicalSize = const Size(700, 600);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: 'en',
    if (signedIn) SessionStore.storageKey: jsonEncode(_session().toJson()),
  });
  final deps = AppDependencies.create(
    store: store,
    adapter: _FakeAdapter(),
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await t.pumpAndSettle();
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
}

BuildContext _ctx(WidgetTester t) => t.element(find.byType(Scaffold).first);

Future<void> _go(WidgetTester t, String path) async {
  GoRouter.of(_ctx(t)).go(path);
  await t.pumpAndSettle();
}

String _location(WidgetTester t) => GoRouter.of(_ctx(t))
    .routeInformationProvider
    .value
    .uri
    .toString();

Brightness _brightness(WidgetTester t) => Theme.of(_ctx(t)).brightness;

/// Changes the theme mode through the real [SettingsCubit].
Future<void> _setMode(WidgetTester t, ThemeMode mode) async {
  await _ctx(t).read<SettingsCubit>().themeModeChanged(mode);
  await t.pumpAndSettle();
}

/// Cycles light -> dark -> system (platform dark, then light) -> light and
/// checks after every step that [probe] returns the same values as before.
Future<void> _cycle(
  WidgetTester t,
  Map<String, Object?> Function() probe,
) async {
  final before = probe();
  expect(_brightness(t), Brightness.light);

  Future<void> check(String step, Brightness expected) async {
    expect(t.takeException(), isNull, reason: step);
    expect(_brightness(t), expected, reason: '$step: brightness');
    final now = probe();
    expect(now.keys, before.keys, reason: step);
    for (final k in before.keys) {
      final b = before[k];
      final n = now[k];
      if (b is State || b is Element) {
        expect(identical(n, b), isTrue, reason: '$step: $k identity');
      } else {
        expect(n, b, reason: '$step: $k');
      }
      if (b is State) expect(b.mounted, isTrue, reason: '$step: $k mounted');
    }
  }

  await _setMode(t, ThemeMode.dark);
  await check('dark', Brightness.dark);

  t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  await _setMode(t, ThemeMode.system);
  await check('system (platform dark)', Brightness.dark);

  t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
  await t.pumpAndSettle();
  await check('system (platform light)', Brightness.light);

  await _setMode(t, ThemeMode.light);
  await check('light', Brightness.light);
}

ScrollableState _scrollableIn(WidgetTester t, Type owner) =>
    t.state<ScrollableState>(find
        .descendant(of: find.byType(owner), matching: find.byType(Scrollable))
        .first);

ScrollPosition _positionIn(WidgetTester t, Type owner) =>
    _scrollableIn(t, owner).position;

void main() {
  testWidgets('form: route, typed text and State survive the theme cycle',
      (t) async {
    await _pump(t);
    await _go(t, '/login');
    final email = find.descendant(
        of: find.byKey(const Key('login-email')),
        matching: find.byType(EditableText));
    await t.enterText(email, 'ana@example.com');
    await t.pumpAndSettle();

    await _cycle(t, () => {
          'location': _location(t),
          'text': t.widget<EditableText>(email).controller.text,
          'controller': t.widget<EditableText>(email).controller,
          'loginState': t.state(find.byType(LoginScreen)),
          'shell': t.element(find.byType(AppShell)),
        });
    expect(_location(t), '/login');
    expect(t.widget<EditableText>(email).controller.text, 'ana@example.com');
  });

  testWidgets('Portal: country filter, scroll offset and State survive',
      (t) async {
    await _pump(t);
    expect(_location(t), '/');
    final filter = find.byType(DropdownButtonFormField<String>);
    await t.tap(filter);
    await t.pumpAndSettle();
    await t.tap(find.text('Bolivia').last);
    await t.pumpAndSettle();
    PortalBloc bloc() => t.element(find.byType(PortalPage)).read<PortalBloc>();
    expect(bloc().state.selectedCountry, 'BO');

    final pos = _positionIn(t, PortalPage);
    expect(pos.maxScrollExtent, greaterThan(40));
    pos.jumpTo(40);
    await t.pumpAndSettle();
    final offset = pos.pixels;
    expect(offset, 40);

    await _cycle(t, () => {
          'location': _location(t),
          'country': t.element(find.byType(PortalPage)).read<PortalBloc>()
              .state
              .selectedCountry,
          'offset': _positionIn(t, PortalPage).pixels,
          'scrollable': _scrollableIn(t, PortalPage),
          'portalState': t.state(find.byType(PortalPage)),
          'shell': t.element(find.byType(AppShell)),
        });
  });

  testWidgets('Case_Map: selected sighting, scroll offset and State survive',
      (t) async {
    await _pump(t, signedIn: true);
    await _go(t, '/cases/c1/follow-up');
    expect(find.byKey(const Key('map-list-item-a')), findsOneWidget);

    final item = find.byKey(const Key('map-list-item-b'));
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
    String? selected() => t
        .element(find.byType(CaseMapSightingList))
        .read<CaseMapBloc>()
        .state
        .selectedId;
    expect(selected(), 'b');

    final pos = _positionIn(t, CaseFollowUpScreen);
    pos.jumpTo(pos.maxScrollExtent / 2);
    await t.pumpAndSettle();
    expect(pos.pixels, greaterThan(0));

    await _cycle(t, () => {
          'location': _location(t),
          'selected': selected(),
          'offset': _positionIn(t, CaseFollowUpScreen).pixels,
          'scrollable': _scrollableIn(t, CaseFollowUpScreen),
          'mapState': t.state(find.byType(CaseMapSection)),
          'shell': t.element(find.byType(AppShell)),
        });
  });
}

