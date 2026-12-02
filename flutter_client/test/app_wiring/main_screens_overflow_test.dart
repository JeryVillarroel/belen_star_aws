// Overflow matrix for the main screens: the real App is pumped with a fake
// HTTP adapter at widths 320, 768 and 1280, text scale 1.0 and 2.0, in the
// light and dark themes. Each case asserts that no exception (including
// RenderFlex overflow) is reported and that a primary action is reachable.
//
// Validates: Requirements 14.5, 15.2, 15.3, 15.4, 15.5, 18.5, 19.1, 19.11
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
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';

const _longName = 'María de los Ángeles Fernández de la Concepción Ramírez';

Map<String, Object?> _case(String id) => {
  'caseId': id,
  'ownerSub': 'sub-1',
  'status': 'ACTIVO',
  'createdAt': '2024-01-02T00:00:00Z',
  'updatedAt': '2024-01-02T00:00:00Z',
  'fullName': _longName,
  'age': 9,
  'gender': 'F',
  'lastSeenAt': '2024-01-01T10:00:00Z',
  'location': {
    'lat': 14.6349,
    'lon': -90.5069,
    'address': 'Zona 1, Avenida Reforma 12-34, Ciudad de Guatemala',
  },
  'clothing': 'Camisa roja de manga larga y pantalón azul oscuro',
  'contact': {
    'fullName': 'Ana Perez',
    'phone': '+50255512345',
    'email': 'ana.perez.con.un.correo.largo@example.com',
  },
};

Map<String, Object?> _public(String id) => {
  'caseId': id,
  'fullName': _longName,
  'age': 9,
  'gender': 'F',
  'status': 'ACTIVO',
  'lastSeenAt': '2024-01-01T10:00:00Z',
  'lastSeenAddress': 'Zona 1, Avenida Reforma 12-34, Ciudad de Guatemala',
  'lat': 14.6349,
  'lon': -90.5069,
  'country': 'GT',
};

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path.replaceFirst(RegExp(r'^/prod'), '');
    Object body = <String, Object?>{};
    var status = 200;
    if (path.endsWith('/users/me')) {
      body = {
        'userSub': 'sub-1',
        'fullName': _longName,
        'email': 'ana@example.com',
        'phone': '+50255512345',
        'country': 'GT',
        'profile': 'Administrador',
        'status': 'ACTIVE',
        'whatsappVerified': true,
      };
    } else if (path == '/public/cases') {
      body = {
        'items': [for (var i = 1; i <= 4; i++) _public('case-$i')],
      };
    } else if (path == '/cases') {
      body = {
        'items': [for (var i = 1; i <= 4; i++) _case('case-$i')],
      };
    } else if (RegExp(r'^/cases/case-\d+$').hasMatch(path)) {
      body = _case('case-1');
    } else if (path.endsWith('/sightings')) {
      body = {'items': <Object?>[]};
    } else if (path == '/admin/users') {
      body = {
        'items': [
          for (var i = 1; i <= 3; i++)
            {
              'userSub': 'u-$i',
              'fullName': _longName,
              'email': 'usuario.con.correo.largo.$i@example.com',
              'phone': '+5025551234$i',
              'country': 'GT',
              'profile': 'Denunciante',
              'status': 'ENABLED',
              'whatsappVerified': i.isEven,
            },
        ],
      };
    } else if (path.endsWith('/stats')) {
      body = {
        'from': '2024-01-01',
        'to': '2024-01-31',
        'casesCreated': 12,
        'statusChanges': 5,
        'sightingsReported': 7,
        'posterGenerations': {
          'total': 3,
          'byResult': {'OK': 3},
        },
        'reportGenerations': {
          'total': 2,
          'byResult': {'OK': 2},
        },
      };
    } else if (path.endsWith('/history')) {
      body = {'items': <Object?>[]};
    } else {
      status = 404;
      body = {'message': 'unscripted $path'};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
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

Session _adminSession() {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id =
      '${_b64({'alg': 'none'})}.'
      '${_b64({
        'sub': 'sub-1',
        'cognito:groups': [ProfileGroup.administrador.claimName],
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
  return Session(
    idToken: id,
    accessToken: 'a',
    refreshToken: 'r',
    expiresAt: exp,
  );
}

class _Screen {
  const _Screen(this.name, this.path, this.signedIn, this.primary);
  final String name;
  final String path;
  final bool signedIn;

  /// Widget that must be present and horizontally inside the viewport once
  /// scrolled into view.
  final Finder Function() primary;
}

Finder _anyAction() => find.byWidgetPredicate(
  (w) => w is ButtonStyleButton || w is ListTile || w is InkWell,
);

Finder _submit() => find.byWidgetPredicate((w) => w is ButtonStyleButton);

final _screens = <_Screen>[
  const _Screen('portal', '/', false, _anyAction),
  const _Screen('public detail', '/cases/public/case-1', false, _anyAction),
  const _Screen('login', '/login', false, _submit),
  const _Screen('register', '/register', false, _submit),
  const _Screen('home', '/home', true, _anyAction),
  const _Screen('case list', '/cases', true, _anyAction),
  const _Screen('case detail', '/cases/case-1', true, _anyAction),
  const _Screen('case form', '/cases/new', true, _anyAction),
  const _Screen('profile', '/profile', true, _submit),
  const _Screen('admin users', '/admin/users', true, _anyAction),
  const _Screen('admin stats', '/admin/stats', true, _anyAction),
  const _Screen('info hub', '/info', false, _anyAction),
  const _Screen('case map', '/cases/case-1/follow-up', true, _anyAction),
];

Future<void> _pumpScreen(
  WidgetTester t,
  _Screen screen, {
  required double width,
  required double scale,
  required ThemeMode mode,
}) async {
  t.view.physicalSize = Size(width, 800);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: 'es',
    SettingsCubit.themeModeKey: ThemeModeCodec.encode(mode),
    if (screen.signedIn)
      SessionStore.storageKey: jsonEncode(_adminSession().toJson()),
  });
  final deps = AppDependencies.create(
    store: store,
    adapter: _FakeAdapter(),
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(screen.path);
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final screen in _screens) {
    for (final width in [320.0, 768.0, 1280.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          testWidgets('${screen.name} @${width.toInt()} x$scale ${mode.name}: '
              'no overflow, action reachable', (t) async {
            await _pumpScreen(
              t,
              screen,
              width: width,
              scale: scale,
              mode: mode,
            );
            expect(t.takeException(), isNull);

            final action = screen.primary();
            expect(
              action,
              findsWidgets,
              reason: 'no primary action on ${screen.name}',
            );
            // Prefer a visible action; otherwise scroll the first into view.
            final target = action.first;
            await t.ensureVisible(target);
            await t.pump(const Duration(milliseconds: 100));
            final rect = t.getRect(target);
            expect(rect.left, greaterThanOrEqualTo(-0.5));
            expect(rect.right, lessThanOrEqualTo(width + 0.5));
            expect(t.takeException(), isNull);
          });
        }
      }
    }
  }
}
