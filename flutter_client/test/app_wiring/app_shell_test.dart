import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect, test, group, setUp, tearDown, setUpAll, tearDownAll;
import 'package:go_router/go_router.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/app_wiring/app_shell.dart';
import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:belen_star/l10n/app_localizations_en.dart';
import 'package:belen_star/l10n/app_localizations_es.dart';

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

Future<void> _pump(
  WidgetTester t, {
  required double width,
  required String lang,
  ProfileGroup? group,
  String path = '/',
}) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: lang,
    if (group != null)
      SessionStore.storageKey: jsonEncode(_session(group).toJson()),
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
  if (path != '/') await _go(t, path);
}

GoRouter _router(WidgetTester t) =>
    GoRouter.of(t.element(find.byType(Scaffold).first));

Future<void> _go(WidgetTester t, String path) async {
  _router(t).go(path);
  await t.pumpAndSettle();
}

String _currentPath(WidgetTester t) =>
    _router(t).routeInformationProvider.value.uri.path;

AppLocalizations _l10n(String lang) =>
    lang == 'es' ? AppLocalizationsEs() : AppLocalizationsEn();

List<String> _infoLabels(AppLocalizations l) => [
      l.infoNavLabel,
      l.infoNavAbout,
      l.infoNavGuide,
      l.infoNavHowItWorks,
      l.infoNavPrevention,
      l.infoNavSafeSharing,
      l.infoNavResources,
      l.infoNavFaq,
      l.infoNavContact,
      l.infoNavPrivacy,
      l.infoNavTerms,
    ];

/// Labels of the destinations that exist before the Info_Group.
List<String> _baseLabels(AppLocalizations l, ProfileGroup? group) {
  if (group == null) return [l.navPortal, l.navSignIn];
  final groups = {group};
  return [
    for (final e in navEntriesFor(groups))
      switch (e) {
        NavEntry.home => l.authHomeTitle,
        NavEntry.cases => groups.every((g) => g == ProfileGroup.denunciante)
            ? l.navMyCases
            : l.navAllCases,
        NavEntry.newCase => l.navNewCase,
        NavEntry.profile => l.navProfile,
        NavEntry.adminUsers => l.navUsers,
        NavEntry.adminStats => l.navStats,
        NavEntry.adminSync => l.navSync,
      },
  ];
}

List<String> _textsIn(WidgetTester t, Finder scope) => [
      for (final e in find
          .descendant(of: scope, matching: find.byType(Text))
          .evaluate())
        (e.widget as Text).data ?? '',
    ];

/// Labels of the side-menu destinations, in order, for the given layout.
List<String> _menuLabels(WidgetTester t, {required bool drawer}) => drawer
    ? [
        for (final e in find.byType(NavigationDrawerDestination).evaluate())
          ..._textsIn(t, find.byElementPredicate((x) => x == e)),
      ]
    : _textsIn(t, find.byType(NavigationRail));

const _groups = <ProfileGroup?>[
  null,
  ProfileGroup.administrador,
  ProfileGroup.policia,
  ProfileGroup.denunciante,
  ProfileGroup.reportador,
];

String _groupName(ProfileGroup? g) => g?.name ?? 'anonymous';

void main() {
  final infoKindsNonHub = infoRouteKinds.where((k) => k != RouteKind.infoHub);

  group('selectedIndexForRoute', () {
    final paths = [
      '/',
      '/login',
      for (final k in infoRouteKinds) routeTemplates[k]!,
    ];

    for (final k in infoRouteKinds) {
      test('${k.name} selects only its own entry', () {
        final p = routeTemplates[k]!;
        expect(selectedIndexForRoute(paths, RouteCodec.parse(p), p),
            paths.indexOf(p));
      });
    }

    test('a non-info route selects no Info_Entry', () {
      final firstInfo = paths.indexOf(routeTemplates[RouteKind.infoHub]!);
      expect(selectedIndexForRoute(paths, RouteCodec.parse('/login'), '/login'),
          lessThan(firstInfo));
      expect(selectedIndexForRoute(paths, RouteCodec.parse('/'), '/'),
          lessThan(firstInfo));
    });
  });

  // Feature: sidebar-public-pages-nav, Property 1: Trailing slash does not
  // change selection
  // **Validates: Requirements 4.4, 8.5**
  final nonHubKinds = any.choose(infoKindsNonHub.toList());
  final allPaths = [
    '/',
    '/login',
    for (final k in infoRouteKinds) routeTemplates[k]!,
  ];
  Glados(nonHubKinds, ExploreConfig(numRuns: 100)).test(
      'Feature: sidebar-public-pages-nav, Property 1: trailing slash does not '
      'change selection', (kind) {
    final p = routeTemplates[kind]!;
    final without = selectedIndexForRoute(allPaths, RouteCodec.parse(p), p);
    final withSlash =
        selectedIndexForRoute(allPaths, RouteCodec.parse('$p/'), '$p/');
    expect(withSlash, without);
    expect(without, allPaths.indexOf(p));
  });

  for (final lang in ['es', 'en']) {
    for (final group in _groups) {
      final name = '$lang/${_groupName(group)}';

      testWidgets('expanded: Info_Entries in order below existing ($name)',
          (t) async {
        await _pump(t, width: 1400, lang: lang, group: group);
        final l = _l10n(lang);
        expect(_menuLabels(t, drawer: true),
            [..._baseLabels(l, group), ..._infoLabels(l)]);
      });

      testWidgets('medium: Info_Entries in order below existing ($name)',
          (t) async {
        await _pump(t, width: 800, lang: lang, group: group);
        final l = _l10n(lang);
        final expected = [..._baseLabels(l, group), ..._infoLabels(l)];
        expect(find.byType(NavigationRail), findsOneWidget);
        final labels = _menuLabels(t, drawer: false)
            .where(expected.contains)
            .toList();
        expect(labels, expected);
      });

      testWidgets('compact: Bottom_Bar unchanged ($name)', (t) async {
        await _pump(t, width: 400, lang: lang, group: group);
        final l = _l10n(lang);
        final bar = find.byType(NavigationBar);
        expect(bar, findsOneWidget);
        expect(
          [
            for (final e in find.byType(NavigationDestination).evaluate())
              (e.widget as NavigationDestination).label,
          ],
          [..._baseLabels(l, group), l.infoNavLabel],
        );
        expect(find.byType(NavigationDestination).evaluate().length,
            _baseLabels(l, group).length + 1);
      });
    }
  }

  testWidgets('compact: "Información" is selected on any Info_Page',
      (t) async {
    await _pump(t, width: 400, lang: 'es');
    final l = _l10n('es');
    for (final k in infoRouteKinds) {
      await _go(t, routeTemplates[k]!);
      final bar = t.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations[bar.selectedIndex],
          isA<NavigationDestination>()
              .having((d) => d.label, 'label', l.infoNavLabel),
          reason: k.name);
    }
  });

  testWidgets('expanded: tapping each Info_Entry navigates to its path',
      (t) async {
    await _pump(t, width: 1400, lang: 'en');
    final base = _baseLabels(_l10n('en'), null).length;
    for (var i = 0; i < infoRouteKinds.length; i++) {
      // Leave the info area first so each tap is a real navigation.
      await _go(t, '/login');
      final dest = find.byType(NavigationDrawerDestination).at(base + i);
      await t.ensureVisible(dest);
      await t.tap(dest);
      await t.pumpAndSettle();
      expect(_currentPath(t), routeTemplates[infoRouteKinds[i]],
          reason: infoRouteKinds[i].name);
    }
  });

  testWidgets('expanded: an Info_Page selects only its entry', (t) async {
    await _pump(t, width: 1400, lang: 'en');
    final base = _baseLabels(_l10n('en'), null).length;
    for (var i = 0; i < infoRouteKinds.length; i++) {
      await _go(t, routeTemplates[infoRouteKinds[i]]!);
      final drawer = t.widget<NavigationDrawer>(find.byType(NavigationDrawer));
      expect(drawer.selectedIndex, base + i, reason: infoRouteKinds[i].name);
    }
  });

  testWidgets('medium: an Info_Page selects only its entry', (t) async {
    await _pump(t, width: 800, lang: 'en');
    final base = _baseLabels(_l10n('en'), null).length;
    for (var i = 0; i < infoRouteKinds.length; i++) {
      await _go(t, routeTemplates[infoRouteKinds[i]]!);
      final rail = t.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, base + i, reason: infoRouteKinds[i].name);
    }
  });

  testWidgets('trailing slash keeps the same entry selected', (t) async {
    await _pump(t, width: 1400, lang: 'en');
    final base = _baseLabels(_l10n('en'), null).length;
    for (final k in infoKindsNonHub) {
      await _go(t, '${routeTemplates[k]!}/');
      final drawer = t.widget<NavigationDrawer>(find.byType(NavigationDrawer));
      expect(drawer.selectedIndex, base + infoRouteKinds.indexOf(k),
          reason: k.name);
    }
  });

  testWidgets('a non-info route selects no Info_Entry', (t) async {
    await _pump(t, width: 1400, lang: 'en');
    final base = _baseLabels(_l10n('en'), null).length;
    await _go(t, '/login');
    final drawer = t.widget<NavigationDrawer>(find.byType(NavigationDrawer));
    expect(drawer.selectedIndex, lessThan(base));
  });

  testWidgets('Info_Footer keeps its eleven links', (t) async {
    await _pump(t, width: 1400, lang: 'es');
    final l = _l10n('es');
    expect(find.byType(InfoFooter), findsOneWidget);
    for (final k in infoRouteKinds) {
      final link = find.byKey(Key('info-footer-${k.name}'));
      expect(link, findsOneWidget, reason: k.name);
      expect(
          find.descendant(of: link, matching: find.text(infoPageTitle(l, k))),
          findsOneWidget);
    }
  });
}
