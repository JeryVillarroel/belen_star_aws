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
import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/settings/presentation/language_switch.dart';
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
  double height = 2400,
  String lang = 'en',
  ProfileGroup? group,
  double textScale = 1,
  String? themeMode,
}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: lang,
    if (themeMode != null) 'bs.themeMode': themeMode,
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
}

Future<void> _go(WidgetTester t, String path) async {
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(path);
  await t.pumpAndSettle();
}

AppLocalizations _l10n(String lang) =>
    lang == 'es' ? AppLocalizationsEs() : AppLocalizationsEn();

ThemeMode _appThemeMode(WidgetTester t) =>
    t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

final _languageSwitch = find.byType(LanguageSwitch);
final _themeSwitch = find.byKey(const Key('theme-switch'));
final _themeMenu = find.byKey(const Key('theme-menu'));
final _languageMenu = find.byKey(const Key('language-menu'));

Future<void> _selectTheme(WidgetTester t, String label) async {
  final seg = find.descendant(of: _themeSwitch, matching: find.text(label));
  await t.ensureVisible(seg);
  await t.tap(seg);
  await t.pumpAndSettle();
}

const _groups = <ProfileGroup?>[
  null,
  ProfileGroup.administrador,
  ProfileGroup.policia,
  ProfileGroup.denunciante,
  ProfileGroup.reportador,
];

String _groupName(ProfileGroup? g) => g?.name ?? 'anonymous';

void main() {
  for (final lang in ['es', 'en']) {
    testWidgets('expanded: ThemeSwitch is below LanguageSwitch ($lang)',
        (t) async {
      await _pump(t, width: 1400, lang: lang);
      final l = _l10n(lang);
      expect(_languageSwitch, findsOneWidget);
      expect(_themeSwitch, findsOneWidget);
      expect(
          find.descendant(of: _themeSwitch, matching: find.text(l.themeLight)),
          findsOneWidget);
      expect(
          find.descendant(of: _themeSwitch, matching: find.text(l.themeDark)),
          findsOneWidget);
      final lang0 = t.getRect(_languageSwitch);
      final theme = t.getRect(_themeSwitch);
      expect(theme.top, greaterThanOrEqualTo(lang0.bottom));
    });

    testWidgets('medium: ThemeMenu follows the language menu ($lang)',
        (t) async {
      await _pump(t, width: 800, lang: lang);
      expect(_languageMenu, findsOneWidget);
      expect(_themeMenu, findsOneWidget);
      expect(find.byTooltip(_l10n(lang).theme), findsOneWidget);
      expect(t.getRect(_themeMenu).top,
          greaterThanOrEqualTo(t.getRect(_languageMenu).bottom));
    });

    testWidgets('compact: ThemeSwitch follows LanguageSwitch in app bar ($lang)',
        (t) async {
      await _pump(t, width: 400, lang: lang);
      expect(find.byType(AppBar), findsOneWidget);
      for (final f in [_languageSwitch, _themeSwitch]) {
        expect(find.descendant(of: find.byType(AppBar), matching: f),
            findsOneWidget);
      }
      final a = t.getRect(_languageSwitch);
      final b = t.getRect(_themeSwitch);
      expect(b.left, greaterThanOrEqualTo(a.right - 0.5));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('selecting Dark then Light changes MaterialApp.themeMode',
      (t) async {
    await _pump(t, width: 1400, lang: 'en');
    expect(_appThemeMode(t), ThemeMode.light);
    await _selectTheme(t, 'Dark');
    expect(_appThemeMode(t), ThemeMode.dark);
    await _selectTheme(t, 'Light');
    expect(_appThemeMode(t), ThemeMode.light);
  });

  testWidgets('medium: menu selects Dark then Light', (t) async {
    await _pump(t, width: 800, lang: 'en');
    await t.tap(_themeMenu);
    await t.pumpAndSettle();
    await t.tap(find.text('Dark').last);
    await t.pumpAndSettle();
    expect(_appThemeMode(t), ThemeMode.dark);
    await t.tap(_themeMenu);
    await t.pumpAndSettle();
    await t.tap(find.text('Light').last);
    await t.pumpAndSettle();
    expect(_appThemeMode(t), ThemeMode.light);
  });

  testWidgets('profile screen selector shows the same mode, and back',
      (t) async {
    await _pump(t, width: 1400, lang: 'en', group: ProfileGroup.denunciante);
    await _go(t, '/profile');
    final profileSelector = find.byWidgetPredicate((w) =>
        w is SegmentedButton<ThemeMode> &&
        w.segments.length == 3 &&
        w.segments.any((s) => s.value == ThemeMode.system));
    expect(profileSelector, findsOneWidget);
    Set<ThemeMode> profileSel() =>
        t.widget<SegmentedButton<ThemeMode>>(profileSelector).selected;
    Set<ThemeMode> shellSel() =>
        t
            .widget<SegmentedButton<ThemeMode>>(find.descendant(
                of: _themeSwitch, matching: find.byType(SegmentedButton<ThemeMode>)))
            .selected;

    expect(profileSel(), {ThemeMode.light});
    await _selectTheme(t, 'Dark');
    expect(profileSel(), {ThemeMode.dark});

    final light = find.descendant(
        of: profileSelector, matching: find.text('Light'));
    await t.ensureVisible(light);
    await t.tap(light);
    await t.pumpAndSettle();
    expect(shellSel(), {ThemeMode.light});
    expect(_appThemeMode(t), ThemeMode.light);
  });

  for (final group in _groups) {
    final name = _groupName(group);
    for (final entry in {1400.0: 'expanded', 800.0: 'medium', 400.0: 'compact'}
        .entries) {
      testWidgets('selector present at ${entry.value} ($name)', (t) async {
        await _pump(t, width: entry.key, group: group);
        expect(entry.key == 800 ? _themeMenu : _themeSwitch, findsOneWidget);
      });
    }

    testWidgets('compact: Bottom_Bar destinations unchanged ($name)',
        (t) async {
      await _pump(t, width: 400, group: group);
      final l = _l10n('en');
      final base = group == null
          ? [l.navPortal, l.navSignIn]
          : [
              for (final e in navEntriesFor({group}))
                switch (e) {
                  NavEntry.home => l.authHomeTitle,
                  NavEntry.cases => group == ProfileGroup.denunciante
                      ? l.navMyCases
                      : l.navAllCases,
                  NavEntry.newCase => l.navNewCase,
                  NavEntry.profile => l.navProfile,
                  NavEntry.adminUsers => l.navUsers,
                  NavEntry.adminStats => l.navStats,
                  NavEntry.adminSync => l.navSync,
                },
            ];
      expect([
        for (final e in find.byType(NavigationDestination).evaluate())
          (e.widget as NavigationDestination).label,
      ], [...base, l.infoNavLabel]);
    });
  }

  group('200% text scale', () {
    testWidgets('expanded: selectors do not overlap each other or entries',
        (t) async {
      await _pump(t, width: 1400, textScale: 2);
      expect(t.takeException(), isNull);
      final a = t.getRect(_languageSwitch);
      final b = t.getRect(_themeSwitch);
      expect(a.overlaps(b), isFalse);
      for (final e in find.byType(NavigationDrawerDestination).evaluate()) {
        final r = t.getRect(find.byElementPredicate((x) => x == e));
        expect(r.overlaps(a), isFalse);
        expect(r.overlaps(b), isFalse);
      }
    });

    testWidgets('medium: menus do not overlap each other or the rail',
        (t) async {
      await _pump(t, width: 800, textScale: 2);
      expect(t.takeException(), isNull);
      final a = t.getRect(_languageMenu);
      final b = t.getRect(_themeMenu);
      expect(a.overlaps(b), isFalse);
      final firstDest = t.getRect(find.byIcon(Icons.public));
      expect(firstDest.overlaps(a), isFalse);
      expect(firstDest.overlaps(b), isFalse);
    });

    testWidgets('compact: selectors do not overlap each other', (t) async {
      await _pump(t, width: 400, textScale: 2);
      expect(t.takeException(), isNull);
      expect(t.getRect(_languageSwitch).overlaps(t.getRect(_themeSwitch)),
          isFalse);
    });

    for (final width in [1400.0, 800.0]) {
      testWidgets('short viewport at $width: selectors reachable by scrolling',
          (t) async {
        await _pump(t, width: width, height: 300, textScale: 2);
        expect(t.takeException(), isNull);
        final target = width == 800 ? _themeMenu : _themeSwitch;
        final lang = width == 800 ? _languageMenu : _languageSwitch;
        await t.scrollUntilVisible(target, 100,
            scrollable: find.byType(Scrollable).first);
        await t.scrollUntilVisible(lang, -100,
            scrollable: find.byType(Scrollable).first);
        await t.scrollUntilVisible(target, 100,
            scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        final r = t.getRect(target);
        expect(r.bottom, lessThanOrEqualTo(300));
        expect(r.top, greaterThanOrEqualTo(0));
        if (width == 1400) {
          await _selectTheme(t, 'Dark');
          expect(_appThemeMode(t), ThemeMode.dark);
        }
      });
    }
  });
}



