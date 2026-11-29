// Preservation tests for header-logout-button-visibility-fix.
// Property 2: behavior outside the bug condition is unchanged.
// Observed on UNFIXED code; must PASS before and after the fix.
// Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final Object body = options.uri.path.endsWith('/users/me')
        ? <String, Object?>{
            'userSub': 'sub-1',
            'fullName': 'Ana',
            'email': 'ana@example.com',
            'phone': '+50255512345',
            'country': 'GT',
            'profile': 'Administrador',
            'status': 'ACTIVE',
            'whatsappVerified': true,
          }
        : <Object?>[];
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

Session _session(ProfileGroup group) {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id = '${_b64({'alg': 'none'})}.'
      '${_b64({
        'sub': 'sub-1',
        'cognito:groups': [group.claimName],
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
  return Session(
      idToken: id, accessToken: 'a', refreshToken: 'r', expiresAt: exp);
}

Future<void> _pump(WidgetTester t,
    {required double width,
    required String themeMode,
    required bool authenticated,
    String locale = 'en'}) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: locale,
    SettingsCubit.themeModeKey: themeMode,
    if (authenticated)
      SessionStore.storageKey:
          jsonEncode(_session(ProfileGroup.administrador).toJson()),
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

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

GoRouter _router(WidgetTester t) =>
    GoRouter.of(t.element(find.byType(Scaffold).first));

String _location(WidgetTester t) =>
    _router(t).routerDelegate.currentConfiguration.uri.path;

const _widths = [360.0, 700.0, 1200.0];
const _visitorRoutes = [
  '/',
  '/login',
  '/register',
  '/forgot-password',
  '/onboarding',
];

void main() {
  // 3.3: visitors never see the sign-out button.
  for (final mode in ['light', 'dark']) {
    for (final width in _widths) {
      for (final route in _visitorRoutes) {
        testWidgets('visitor has no sign-out: $route $mode w=$width', (t) async {
          await _pump(t,
              width: width, themeMode: mode, authenticated: false);
          _router(t).go(route);
          await t.pumpAndSettle();
          expect(find.byKey(const Key('sign-out')), findsNothing);
        });
      }
    }
  }

  // 3.2: Dark Home button is legible. Unfixed baseline observed at ~3.16:1
  // (illuminatedGreen on the dark app bar), so the floor here is 3.0.
  for (final width in _widths) {
    testWidgets('dark Home sign-out keeps baseline contrast w=$width',
        (t) async {
      await _pump(t, width: width, themeMode: 'dark', authenticated: true);
      _router(t).go('/home');
      await t.pumpAndSettle();
      final button = find.byKey(const Key('sign-out'));
      expect(button, findsOneWidget);
      final icon =
          find.descendant(of: button, matching: find.byIcon(Icons.logout));
      final fg = IconTheme.of(t.element(icon)).color!;
      final theme = Theme.of(t.element(button));
      final ratio = _contrast(fg, theme.appBarTheme.backgroundColor!);
      expect(ratio, greaterThanOrEqualTo(3.0),
          reason: 'dark Home contrast $ratio fg=$fg');
    });
  }

  // 3.4: language and theme switches render without overflow.
  for (final width in _widths) {
    for (final route in ['/', '/login']) {
      testWidgets('switches render without overflow: $route w=$width',
          (t) async {
        await _pump(t, width: width, themeMode: 'light', authenticated: false);
        _router(t).go(route);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final cubit = t
            .element(find.byType(Scaffold).first)
            .read<SettingsCubit>();
        await cubit.localeChanged(const Locale('es'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await cubit.themeModeChanged(ThemeMode.dark);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await cubit.localeChanged(const Locale('en'));
        await cubit.themeModeChanged(ThemeMode.light);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }

  // 3.1: tapping the Home button emits SignedOut and navigates to '/'.
  testWidgets('tapping Home sign-out signs out and goes to /', (t) async {
    await _pump(t, width: 1200, themeMode: 'light', authenticated: true);
    _router(t).go('/home');
    await t.pumpAndSettle();
    final button = find.byKey(const Key('sign-out'));
    expect(button, findsOneWidget);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(_location(t), '/');
    expect(find.byKey(const Key('sign-out')), findsNothing);
  });

  // 3.5 / 3.6: localized label and Icons.logout on Home.
  for (final entry in {'es': 'Cerrar sesión', 'en': 'Sign out'}.entries) {
    testWidgets('Home sign-out label and icon in ${entry.key}', (t) async {
      await _pump(t,
          width: 1200,
          themeMode: 'light',
          authenticated: true,
          locale: entry.key);
      _router(t).go('/home');
      await t.pumpAndSettle();
      final button = find.byKey(const Key('sign-out'));
      expect(button, findsOneWidget);
      expect(find.descendant(of: button, matching: find.text(entry.value)),
          findsOneWidget);
      expect(find.descendant(of: button, matching: find.byIcon(Icons.logout)),
          findsOneWidget);
    });
  }
}
