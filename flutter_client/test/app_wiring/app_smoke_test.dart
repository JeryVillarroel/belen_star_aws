import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';

/// Answers every request locally: `GET /users/me` with a verified profile,
/// everything else with an empty list.
class _FakeAdapter implements HttpClientAdapter {
  final List<String> paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add('${options.method} ${options.uri.path}');
    final Object body = options.uri.path.endsWith('/users/me')
        ? <String, Object?>{
            'userSub': 'sub-1',
            'fullName': 'Ana',
            'email': 'ana@example.com',
            'phone': '+50255512345',
            'country': 'GT',
            'profile': 'Denunciante',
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

Session _session() {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id = '${_b64({'alg': 'none'})}.'
      '${_b64({
        'sub': 'sub-1',
        'cognito:groups': ['Denunciante'],
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
  return Session(
      idToken: id, accessToken: 'a', refreshToken: 'r', expiresAt: exp);
}

Future<FakeBrowserMetadata> _pumpApp(
  WidgetTester t, {
  Session? session,
}) async {
  t.view.physicalSize = const Size(1400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = InMemoryKeyValueStore({
    // Default locale is English; these tests assert Spanish text.
    'bs.locale': 'es',
    if (session != null) SessionStore.storageKey: jsonEncode(session.toJson()),
  });
  final metadata = FakeBrowserMetadata();
  final deps = AppDependencies.create(
    store: store,
    adapter: _FakeAdapter(),
    browserMetadata: metadata,
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await t.pumpAndSettle();
  // Dispose the tree so the inactivity timer is cancelled.
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
  return metadata;
}

GoRouter _router(WidgetTester t) =>
    GoRouter.of(t.element(find.byType(Scaffold).first));

void main() {
  testWidgets('anonymous start shows the portal and syncs the app name',
      (t) async {
    final metadata = await _pumpApp(t);
    expect(find.text('Estrella de Belén'), findsWidgets);
    expect(metadata.last, 'Estrella de Belén');
    // Anonymous navigation offers Portal and Sign in.
    expect(find.text('Iniciar sesión'), findsWidgets);
  });

  testWidgets('protected route sends an anonymous visitor to login',
      (t) async {
    await _pumpApp(t);
    _router(t).go('/cases');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('login-email')), findsOneWidget);
  });

  testWidgets('language switch updates the browser metadata name', (t) async {
    final metadata = await _pumpApp(t);
    await t.tap(find.text('English').first);
    await t.pumpAndSettle();
    expect(metadata.last, 'Belen Star');
  });

  testWidgets('restored session opens home with the group navigation',
      (t) async {
    await _pumpApp(t, session: _session());
    _router(t).go('/home');
    await t.pumpAndSettle();
    // Denunciante entries: home, cases, new case, profile (no admin).
    expect(find.text('Registrar caso'), findsWidgets);
    expect(find.text('Usuarios'), findsNothing);
    // Admin-only route is denied and redirected to home.
    _router(t).go('/admin/users');
    // The snackbar auto-dismisses, so avoid pumpAndSettle here.
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('No tienes acceso a esa sección.'), findsOneWidget);
  });
}
