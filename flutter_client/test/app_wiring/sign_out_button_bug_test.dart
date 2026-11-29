// Bug condition exploration for header-logout-button-visibility-fix.
// Property 1: an authenticated user sees exactly one sign-out button on every
// route, with contrast >= 4.5:1 against the header background.
// Validates: Requirements 1.1, 1.2 (expected behavior 2.1, 2.2).
// EXPECTED TO FAIL on unfixed code.
import 'dart:convert';
import 'dart:math' as math;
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
    {required double width, required String themeMode}) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: 'en',
    SettingsCubit.themeModeKey: themeMode,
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

const _routes = ['/home', '/cases', '/profile', '/admin/users', '/admin/stats', '/about'];
const _widths = [360.0, 700.0, 1200.0];

void main() {
  for (final mode in ['light', 'dark']) {
    for (final width in _widths) {
      for (final route in _routes) {
        testWidgets('sign-out visible with contrast: $route $mode w=$width',
            (t) async {
          await _pump(t, width: width, themeMode: mode);
          GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
          await t.pumpAndSettle();

          final button = find.byKey(const Key('sign-out'));
          expect(button, findsOneWidget,
              reason: 'Key(sign-out) missing on $route ($mode, $width)');

          final ctx = t.element(button);
          final theme = Theme.of(ctx);
          final icon = find.descendant(
              of: button, matching: find.byIcon(Icons.logout));
          final fg = IconTheme.of(t.element(icon)).color!;
          final inAppBar = find
              .ancestor(of: button, matching: find.byType(AppBar))
              .evaluate()
              .isNotEmpty;
          final bg = inAppBar
              ? theme.appBarTheme.backgroundColor!
              : theme.scaffoldBackgroundColor;
          final ratio = _contrast(fg, bg);
          expect(ratio, greaterThanOrEqualTo(4.5),
              reason: 'contrast $ratio fg=$fg bg=$bg on $route ($mode, $width)');
        });
      }
    }
  }
}
