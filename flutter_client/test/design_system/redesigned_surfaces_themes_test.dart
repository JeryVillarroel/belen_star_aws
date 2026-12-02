// Per-surface light/dark/system widget test (task 13.4).
//
// `redesignedSurfaces` lists every Redesigned_Surface. Each one is pumped in
// light, dark and system (platform dark and platform light) and must render
// without an exception or overflow, with the expected effective brightness,
// and with every rendered color inside the active theme palette
// (`renderedColors` is a subset of `allowedPalette`). No golden comparison.
//
// Requirements 19.1, 19.3, 19.10, 19.11.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart'
    show sightingMarkerColor;
import 'package:belen_star/core/theme/theme_mode_codec.dart';
import 'package:belen_star/core/widgets/app_snack_bar.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/case_map/presentation/case_map_section.dart';
import 'package:belen_star/features/cases/presentation/status_change_dialog.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';

import '../support/pump_in_themes.dart';

// ---------------------------------------------------------------------------
// Fake backend
// ---------------------------------------------------------------------------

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

final Map<String, Object?> _caseJson = CaseRecord(
  caseId: 'case-1',
  ownerSub: 'sub-1',
  status: 'ACTIVO',
  createdAt: DateTime.utc(2024, 1, 2),
  updatedAt: DateTime.utc(2024, 1, 2),
  data: CaseData(
    fullName: 'Luis Gomez',
    age: 9,
    gender: 'M',
    lastSeenAt: DateTime.utc(2024, 1, 1, 10),
    lat: 14.6349,
    lon: -90.5069,
    address: 'Zona 1',
    clothing: 'Camisa roja',
    country: 'GT',
    contact: const ComplainantContact(
      fullName: 'Ana Perez',
      phone: '+50255512345',
      email: 'ana@example.com',
    ),
  ),
).toJson();

class _Backend implements HttpClientAdapter {
  _Backend({this.whatsappVerified = true});

  final bool whatsappVerified;

  Object _route(RequestOptions o) {
    final p = o.uri.path.replaceFirst(RegExp(r'^/prod'), '');
    if (p == '/users/me') {
      return {
        'userSub': 'sub-1',
        'fullName': 'Ana Perez',
        'email': 'ana@example.com',
        'phone': '+50255512345',
        'country': 'GT',
        'profile': 'Denunciante',
        'status': 'ACTIVE',
        'whatsappVerified': whatsappVerified,
      };
    }
    if (p == '/public/cases') {
      return {
        'items': [
          {
            'caseId': 'case-1',
            'fullName': 'Luis Gomez',
            'age': 9,
            'gender': 'M',
            'lastSeenAddress': 'Zona 1',
            'status': 'ACTIVO',
            'lastSeenAt': '2024-01-01T10:00:00Z',
            'lat': 14.6349,
            'lon': -90.5069,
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
    if (p == '/cases') return {'items': [_caseJson]};
    if (p == '/cases/case-1') return _caseJson;
    if (p == '/cases/case-1/history') {
      return {
        'history': [
          {
            'timestamp': '2024-01-02T10:00:00Z',
            'actor': 'sub-1',
            'action': 'CREATED',
            'status': 'ACTIVO',
          },
        ],
      };
    }
    if (p == '/cases/case-1/sightings') {
      return {
        'items': [
          {
            'sightingId': 's1',
            'location': {'lat': 14.64, 'lon': -90.51},
            'description': 'Visto cerca del parque',
            'createdAt': DateTime.now()
                .toUtc()
                .subtract(const Duration(hours: 2))
                .toIso8601String(),
            'likelyMatch': false,
          },
        ],
      };
    }
    if (p == '/admin/users') {
      return {
        'items': [
          for (final (i, s) in ['ENABLED', 'DISABLED'].indexed)
            {
              'userSub': 'u$i',
              'fullName': 'Usuario $i',
              'email': 'u$i@example.com',
              'phone': '+5025550000$i',
              'country': 'GT',
              'profile': 'Denunciante',
              'status': s,
              'whatsappVerified': true,
            },
        ],
      };
    }
    if (p.endsWith('/stats')) {
      return {
        'from': '2024-01-01',
        'to': '2024-01-31',
        'casesCreated': 4,
        'statusChanges': 2,
        'sightingsReported': 3,
        'posterGenerations': {
          'total': 1,
          'byResult': {'OK': 1},
        },
        'reportGenerations': {
          'total': 1,
          'byResult': {'OK': 1},
        },
        'publishAttempts': {
          'total': 2,
          'byChannel': {'X': 2},
          'byResult': {'OK': 2},
        },
        'notifications': {
          'byChannel': {'EMAIL': 3},
          'byResult': {'OK': 3},
        },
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

// ---------------------------------------------------------------------------
// Registry
// ---------------------------------------------------------------------------

/// Pumps one surface under [mode] with the given [platform] brightness.
typedef SurfacePump =
    Future<void> Function(WidgetTester t, ThemeMode mode, Brightness platform);

class RedesignedSurface {
  const RedesignedSurface(this.name, this.pump, {this.relaxedPalette = false});

  final String name;
  final SurfacePump pump;

  /// Surfaces that paint photos or map tiles: the palette check also allows
  /// the colors of [_isImageFill].
  final bool relaxedPalette;
}

Future<void> _flush(WidgetTester t, [int steps = 12]) async {
  for (var i = 0; i < steps; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Mounts the real App as [group] (null: anonymous), at [path] and [size].
RedesignedSurface _route(
  String name,
  String path, {
  ProfileGroup? group,
  Size size = const Size(1280, 2400),
  bool whatsappVerified = true,
  bool relaxedPalette = false,
}) => RedesignedSurface(name, (t, mode, platform) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.platformBrightnessTestValue = platform;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    'bs.locale': 'es',
    'bs.themeMode': ThemeModeCodec.encode(mode),
    if (group != null)
      SessionStore.storageKey: jsonEncode(_session(group).toJson()),
  });
  final deps = AppDependencies.create(
    store: store,
    adapter: _Backend(whatsappVerified: whatsappVerified),
    browserMetadata: FakeBrowserMetadata(),
    locationProvider: _NoLocation(),
    logEnabled: false,
  );
  await t.pumpWidget(App(dependencies: deps));
  await _flush(t);
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
  });
  if (path != '/') {
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(path);
    await _flush(t);
  }
}, relaxedPalette: relaxedPalette);

/// Mounts [build] inside the themed MaterialApp of `pumpInTheme`.
RedesignedSurface _widget(
  String name,
  Widget Function() build, {
  Size size = const Size(400, 800),
  bool settle = true,
  bool relaxedPalette = false,
  Future<void> Function(WidgetTester t)? after,
}) => RedesignedSurface(name, (t, mode, platform) async {
  await pumpInTheme(
    t,
    build(),
    mode: mode,
    platform: platform,
    size: size,
    settle: settle,
  );
  if (after != null) await after(t);
}, relaxedPalette: relaxedPalette);

class _OkTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class _MapRepo implements CaseMapRepository {
  @override
  Future<List<Sighting>> sightings(String caseId) async => [
    Sighting(
      sightingId: 'a',
      lat: 19.41,
      lon: -99.1,
      description: 'desc a',
      reportedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      likelyMatch: false,
    ),
  ];
}

Widget _caseMap() => SingleChildScrollView(
  child: CaseMapSection(
    record: CaseRecord.fromJson({
      'caseId': 'c1',
      'ownerSub': 'owner',
      'status': 'ACTIVO',
      'person': {'fullName': 'Ana', 'age': 30},
      'disappearance': {
        'lastSeenAt': '2025-01-01T10:00:00Z',
        'location': {'lat': 19.4, 'lon': -99.1},
      },
    }),
    capabilities: CaseCapabilities.derive(
      const Viewer(
        sub: 'owner',
        groups: {ProfileGroup.denunciante},
        whatsappVerified: true,
      ),
      ownerSub: 'owner',
      status: 'ACTIVO',
    ),
    repository: _MapRepo(),
    tileProvider: _OkTiles(),
  ),
);

/// A button that runs [open] on tap; the test taps it and settles.
Widget _opener(void Function(BuildContext) open) => Builder(
  builder: (context) => Center(
    child: TextButton(
      key: const Key('opener'),
      onPressed: () => open(context),
      child: const Text('open'),
    ),
  ),
);

Future<void> _tapOpener(WidgetTester t) async {
  await t.tap(find.byKey(const Key('opener')));
  await t.pumpAndSettle();
}

final List<RedesignedSurface> redesignedSurfaces = [
  // Shell at three breakpoints (AppBar + bottom bar, rail, drawer) and the
  // Info_Footer / Portal carousel / Case_Card rendered inside it.
  _route('shell compact (AppBar, bottom bar) + portal', '/', size: const Size(400, 2400)),
  _route('shell medium (rail) + portal', '/', size: const Size(800, 2400)),
  _route('shell expanded (drawer) + portal', '/', size: const Size(1400, 2400)),
  _route('shell compact signed in', '/home',
      group: ProfileGroup.denunciante, size: const Size(400, 2400)),
  _route('shell medium signed in', '/home',
      group: ProfileGroup.denunciante, size: const Size(800, 2400)),
  _widget('InfoFooter', () => const InfoFooter(), size: const Size(400, 800)),
  _route('public detail', '/cases/public/case-1'),
  _route('login', '/login'),
  _route('register', '/register'),
  _route('forgot password', '/forgot-password'),
  _route('onboarding', '/onboarding',
      group: ProfileGroup.denunciante, whatsappVerified: false),
  _route('home (denunciante)', '/home', group: ProfileGroup.denunciante),
  _route('home (policia)', '/home', group: ProfileGroup.policia),
  _route('case list', '/cases', group: ProfileGroup.denunciante),
  _route('case detail', '/cases/case-1', group: ProfileGroup.denunciante),
  _route('case history', '/cases/case-1/history',
      group: ProfileGroup.denunciante),
  _route('case form (new)', '/cases/new', group: ProfileGroup.denunciante),
  _route('case form (edit)', '/cases/case-1/edit',
      group: ProfileGroup.denunciante),
  _route('case media', '/cases/case-1/media', group: ProfileGroup.denunciante),
  _route('sighting form', '/cases/case-1/sightings/new',
      group: ProfileGroup.denunciante),
  _route('case follow-up (Case_Map)', '/cases/case-1/follow-up',
      group: ProfileGroup.denunciante, relaxedPalette: true),
  _route('profile', '/profile', group: ProfileGroup.denunciante),
  _route('admin users', '/admin/users', group: ProfileGroup.administrador),
  _route('admin stats', '/admin/stats', group: ProfileGroup.administrador),
  _route('admin user stats', '/admin/users/u0/stats',
      group: ProfileGroup.administrador),
  _route('info hub', '/info'),
  _route('info about', '/about'),
  _route('info guide', '/help/missing-person'),
  _route('info how it works', '/how-it-works'),
  _route('info prevention', '/prevention'),
  _route('info safe sharing', '/safe-sharing'),
  _route('info resources', '/resources'),
  _route('info faq', '/faq'),
  _route('info contact', '/contact'),
  _route('info privacy', '/privacy'),
  _route('info terms', '/terms'),
  _route('not found', '/does-not-exist'),
  _widget('empty state view', () => const EmptyStateView(
        icon: Icons.inbox_outlined,
        title: 'Sin resultados',
      )),
  _widget('error state view', () => ErrorStateView(
        message: 'Error al cargar',
        onRetry: () {},
      )),
  _widget('SkeletonBox / SkeletonList', () => const Column(children: [
        SkeletonBox(width: 200, height: 24),
        SkeletonList(),
      ]), settle: false),
  _widget('CaseMapView with Filter_Bar and Detail_Sheet', _caseMap,
      size: const Size(400, 1400),
      settle: false,
      relaxedPalette: true,
      after: (t) async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        final item = find.byKey(const Key('map-list-item-a'));
        await t.ensureVisible(item);
        await t.tap(item);
        await t.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('map-popup')), findsOneWidget);
      }),
  _widget('dialog', () => _opener((c) => showDialog<void>(
        context: c,
        builder: (_) => AlertDialog(
          title: const Text('Titulo'),
          content: const Text('Contenido'),
          actions: [TextButton(onPressed: () {}, child: const Text('OK'))],
        ),
      )), after: _tapOpener),
  _widget('status change dialog', () => _opener((c) =>
      showStatusChangeDialog(c, currentStatus: 'ACTIVO')),
      after: _tapOpener),
  _widget('snackbar', () => _opener((c) =>
      showFeedbackSnackBar(ScaffoldMessenger.of(c), 'Guardado')),
      after: _tapOpener),
  _widget('bottom sheet', () => _opener((c) => showModalBottomSheet<void>(
        context: c,
        builder: (_) => const SizedBox(
          height: 200,
          child: Center(child: Text('Hoja')),
        ),
      )), after: _tapOpener),
];

// ---------------------------------------------------------------------------
// Loop
// ---------------------------------------------------------------------------

/// (label, mode, platform brightness, expected effective brightness)
const _modes = <(String, ThemeMode, Brightness, Brightness)>[
  ('light', ThemeMode.light, Brightness.dark, Brightness.light),
  ('dark', ThemeMode.dark, Brightness.light, Brightness.dark),
  ('system-dark', ThemeMode.system, Brightness.dark, Brightness.dark),
  ('system-light', ThemeMode.system, Brightness.light, Brightness.light),
];

void main() {
  for (final surface in redesignedSurfaces) {
    for (final (label, mode, platform, expected) in _modes) {
      testWidgets('${surface.name} renders in $label', (tester) async {
        await surface.pump(tester, mode, platform);
        final error = tester.takeException();
        expect(error, isNull, reason: 'Exception or overflow: $error');

        final context = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(context).brightness, expected);

        final palette = allowedPalette(context);
        final outside = renderedColors(tester)
            .where((c) => !isInPalette(c, palette))
            .where((c) => !surface.relaxedPalette || !_isImageFill(c))
            .toSet();
        expect(
          outside,
          isEmpty,
          reason: 'Colors outside the $label palette: $outside',
        );
      });
    }
  }

  testWidgets('logo asset follows the theme brightness', (tester) async {
    for (final b in Brightness.values) {
      expect(AppTheme.logoAsset(b), isNotEmpty);
    }
    expect(
      AppTheme.logoAsset(Brightness.light),
      isNot(AppTheme.logoAsset(Brightness.dark)),
    );
    for (final (label, mode, platform, expected) in _modes) {
      await _route('logo $label', '/login').pump(tester, mode, platform);
      final assets = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<AssetImage>()
          .map((i) => i.assetName)
          .toSet();
      expect(
        assets,
        contains(AppTheme.logoAsset(expected)),
        reason: 'logo in $label',
      );
      expect(
        assets.contains(AppTheme.logoAsset(
          expected == Brightness.dark ? Brightness.light : Brightness.dark,
        )),
        isFalse,
        reason: 'only the logo of the active theme is shown in $label',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

/// Colors allowed on photo and map surfaces besides the theme palette: pure
/// black or white image fills, the fixed sighting marker color
/// (`sightingMarkerColor`, Req 8) and the brand text color drawn on it.
bool _isImageFill(Color c) {
  final rgb = c.toARGB32() & 0xFFFFFF;
  return rgb == 0x000000 ||
      rgb == 0xFFFFFF ||
      rgb == (sightingMarkerColor & 0xFFFFFF) ||
      rgb == (BrandColors.lightText.toARGB32() & 0xFFFFFF);
}
