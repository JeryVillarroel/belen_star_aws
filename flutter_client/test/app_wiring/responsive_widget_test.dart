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
import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';

/// Responsive checks (Req 2.7, 3.4, 18.4, 18.5).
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

Future<void> _pump(
  WidgetTester t, {
  required double width,
  required String path,
  double textScale = 1,
  bool signedIn = false,
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    if (signedIn)
      SessionStore.storageKey: jsonEncode(_session().toJson()),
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
  if (path != '/') {
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(path);
    await t.pumpAndSettle();
  }
}

const _screens = <(String, String, bool)>[
  ('portal', '/', false),
  ('login', '/login', false),
  ('register', '/register', false),
  ('cases list', '/cases', true),
  ('new case', '/cases/new', true),
];

void main() {
  for (final width in <double>[320, 600, 1024, 2560]) {
    for (final (name, path, signedIn) in _screens) {
      testWidgets('$name at width ${width.toInt()}: no overflow, logo visible',
          (t) async {
        await _pump(t, width: width, path: path, signedIn: signedIn);
        expect(t.takeException(), isNull);
        expect(find.byType(AppLogo), findsWidgets);
      });

      testWidgets('$name at width ${width.toInt()}: 200% text scale',
          (t) async {
        await _pump(t,
            width: width, path: path, signedIn: signedIn, textScale: 2);
        expect(t.takeException(), isNull);
        expect(find.byType(AppLogo), findsWidgets);
      });
    }
  }

  for (final (name, path, signedIn) in _screens) {
    testWidgets('$name at width 320: touch targets are at least 44 px',
        (t) async {
      await _pump(t, width: 320, path: path, signedIn: signedIn);
      final buttons = find.byWidgetPredicate((w) =>
          w is ButtonStyleButton || w is IconButton || w is FloatingActionButton);
      for (final e in buttons.evaluate()) {
        final box = e.renderObject as RenderBox?;
        if (box == null || !box.hasSize) continue;
        // Skip buttons that are not on screen (e.g. offstage drawer content).
        if (e.findAncestorWidgetOfExactType<Offstage>()?.offstage ?? false) {
          continue;
        }
        expect(box.size.height, greaterThanOrEqualTo(44),
            reason: '${e.widget.runtimeType} on $name is ${box.size}');
        expect(box.size.width, greaterThanOrEqualTo(44),
            reason: '${e.widget.runtimeType} on $name is ${box.size}');
      }
      expect(t.takeException(), isNull);
    });
  }
}
