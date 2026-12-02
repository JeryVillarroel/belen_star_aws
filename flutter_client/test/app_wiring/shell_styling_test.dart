// Task 4.7: Shell styling at compact, medium and expanded widths in both
// themes (Req 5.4, 5.5, 5.14, 5.15, 5.18, 4.8, 4.9, 19.1, 19.10, 19.11).
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/l10n/app_localizations_en.dart';

import '../support/pump_in_themes.dart' show ThemeCase;

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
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

Session _session(ProfileGroup group) {
  final exp = DateTime.now().add(const Duration(hours: 1));
  final id =
      '${_b64({'alg': 'none'})}.'
      '${_b64({'sub': 'sub-1', 'cognito:groups': [group.claimName], 'exp': exp.millisecondsSinceEpoch ~/ 1000})}.sig';
  return Session(
    idToken: id,
    accessToken: 'a',
    refreshToken: 'r',
    expiresAt: exp,
  );
}

enum _Size {
  compact(400),
  medium(800),
  expanded(1400);

  const _Size(this.width);
  final double width;
}

/// Pumps the whole [App] with the stored theme mode and the opposite
/// platform brightness, so the explicit mode must win.
Future<void> _pump(
  WidgetTester t,
  _Size size,
  ThemeCase theme, {
  ProfileGroup? group,
  Brightness? platform,
}) async {
  t.view.physicalSize = Size(size.width, 2400);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.platformBrightnessTestValue =
      platform ??
      (theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark);
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final store = InMemoryKeyValueStore({
    SettingsCubit.localeKey: 'en',
    SettingsCubit.themeModeKey: switch (theme.mode) {
      ThemeMode.dark => 'dark',
      _ => 'light',
    },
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
  expect(t.takeException(), isNull);
}

ThemeData _theme(WidgetTester t) =>
    Theme.of(t.element(find.byType(Scaffold).first));

Finder _navFinder(_Size s) => switch (s) {
  _Size.compact => find.byType(NavigationBar),
  _Size.medium => find.byType(NavigationRail),
  _Size.expanded => find.byType(NavigationDrawer),
};

Color? _iconColor(WidgetTester t, Finder icon) {
  final e = icon.evaluate().first;
  return (e.widget as Icon).color ?? IconTheme.of(e).color;
}

/// Rendered tests: anonymous visitor at `/`, so "Portal" is selected.
void _forEachCase(
  String name,
  Future<void> Function(WidgetTester t, _Size s, ThemeCase theme) body,
) {
  for (final s in _Size.values) {
    for (final theme in ThemeCase.values) {
      testWidgets('$name [${s.name}, ${theme.name}]', (t) async {
        await _pump(t, s, theme);
        await body(t, s, theme);
        expect(t.takeException(), isNull);
      });
    }
  }
}

void main() {
  _forEachCase('selected destination uses primary styling, others neutral', (
    t,
    s,
    theme,
  ) async {
    final th = _theme(t);
    expect(th.brightness, theme.brightness);
    final nav = _navFinder(s);
    expect(nav, findsOneWidget);
    final selected = find.descendant(of: nav, matching: find.byIcon(Icons.public));
    final other = find.descendant(of: nav, matching: find.byIcon(Icons.login));
    expect(selected, findsWidgets);
    expect(other, findsWidgets);

    final (Color? selWant, Color? otherWant) = switch (s) {
      _Size.compact => (
        th.navigationBarTheme.iconTheme!.resolve({WidgetState.selected})!.color,
        th.navigationBarTheme.iconTheme!.resolve({})!.color,
      ),
      _Size.medium => (
        th.navigationRailTheme.selectedIconTheme!.color,
        th.navigationRailTheme.unselectedIconTheme!.color,
      ),
      _Size.expanded => (
        th.navigationDrawerTheme.iconTheme!.resolve({WidgetState.selected})!.color,
        th.navigationDrawerTheme.iconTheme!.resolve({})!.color,
      ),
    };
    expect(_iconColor(t, selected.first), selWant);
    expect(_iconColor(t, other.first), otherWant);
    expect(selWant, isNot(otherWant));
    // Unselected is neutral; selected is the (contrast-adjusted) primary,
    // which is not the neutral secondary text color.
    expect(otherWant, isNot(th.colorScheme.primary));

    // The nav background and indicator come from the theme.
    switch (s) {
      case _Size.compact:
        // Requirement 20.5 (replaces the 10% primary tint of 5.14 in the
        // light theme, Requirement 1.8): the indicator is the nav token.
        expect(
          th.navigationBarTheme.indicatorColor,
          th.extension<AppTokens>()!.navIndicator,
        );
      case _Size.medium:
        expect(
          th.navigationRailTheme.indicatorColor,
          th.navigationBarTheme.indicatorColor,
        );
      case _Size.expanded:
        // 3 px leading indicator in primary on the selected entry only.
        final bars = find.descendant(
          of: nav,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 3 && w.child is DecoratedBox,
          ),
        );
        expect(bars, findsOneWidget);
        final deco =
            ((bars.evaluate().first.widget as SizedBox).child as DecoratedBox)
                    .decoration
                as BoxDecoration;
        // Requirement 20.5: navIndicatorBar (primary in dark, amber in light).
        expect(deco.color, th.extension<AppTokens>()!.navIndicatorBar);
    }
  });

  _forEachCase('navigation container and divider use theme/token colors', (
    t,
    s,
    theme,
  ) async {
    final th = _theme(t);
    final tokens = th.extension<AppTokens>()!;
    switch (s) {
      case _Size.compact:
        expect(th.navigationBarTheme.backgroundColor, isNotNull);
      case _Size.medium:
      case _Size.expanded:
        final hairline = find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border is BorderDirectional &&
              ((w.decoration as BoxDecoration).border as BorderDirectional)
                      .end
                      .color ==
                  // Requirement 20.4 (replaces hairlineBorder of 5.13 in the
                  // light theme, Requirement 1.8); equal to it in dark.
                  tokens.navDivider,
        );
        expect(hairline, findsWidgets);
        final b =
            ((hairline.evaluate().first.widget as DecoratedBox).decoration
                        as BoxDecoration)
                    .border
                as BorderDirectional;
        expect(b.end.width, 1);
    }
  });

  for (final theme in ThemeCase.values) {
    testWidgets('compact app bar: surface, 1 px bottom border, neutral '
        'foreground [${theme.name}]', (t) async {
      await _pump(t, _Size.compact, theme, group: ProfileGroup.denunciante);
      final th = _theme(t);
      final tokens = th.extension<AppTokens>()!;
      final bar = find.byType(AppBar);
      expect(bar, findsOneWidget);
      expect(th.appBarTheme.backgroundColor, isNotNull);
      expect(th.appBarTheme.foregroundColor, th.colorScheme.onSurface);

      final material = t.widget<Material>(
        find.descendant(of: bar, matching: find.byType(Material)).first,
      );
      expect(material.color, th.appBarTheme.backgroundColor);
      final shape = material.shape! as Border;
      expect(shape.bottom.width, 1);
      expect(shape.bottom.color, tokens.hairlineBorder);
      expect(shape.top, BorderSide.none);

      final icon = find.descendant(
        of: find.byKey(const Key('sign-out')),
        matching: find.byIcon(Icons.logout),
      );
      expect(icon, findsOneWidget);
      expect(_iconColor(t, icon), th.colorScheme.onSurface);
      expect(_iconColor(t, icon), isNot(th.colorScheme.primary));
    });
  }

  group('keyboard focus ring and pointer hover on the sign-out control', () {
    for (final s in _Size.values) {
      for (final theme in ThemeCase.values) {
        testWidgets('[${s.name}, ${theme.name}]', (t) async {
          await _pump(t, s, theme, group: ProfileGroup.denunciante);
          final tokens = _theme(t).extension<AppTokens>()!;
          final control = find.byKey(const Key('sign-out'));
          expect(control, findsOneWidget);
          final material = find
              .descendant(of: control, matching: find.byType(Material))
              .first;
          OutlinedBorder shapeOf() =>
              t.widget<Material>(material).shape! as OutlinedBorder;

          // Hover: pointer overlay uses the hover token.
          // The sign-out button sets foregroundColor through styleFrom, which
          // derives its own overlay instead of AppTokens.hoverOverlay.
          final before = shapeOf().side;
          expect(t.renderObject(material), isNot(paints..rect()));
          final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
          await mouse.addPointer(location: Offset.zero);
          addTearDown(mouse.removePointer);
          await mouse.moveTo(t.getCenter(control));
          await t.pumpAndSettle();
          expect(
            t.renderObject(material),
            paints..rect(),
            reason: 'hover overlay painted',
          );
          await mouse.moveTo(const Offset(1, 1));
          await t.pumpAndSettle();

          // Keyboard focus: 2 px ring in the focus-ring token.
          expect(before.color, isNot(tokens.focusRing));
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          var guard = 0;
          bool focused() => FocusManager.instance.primaryFocus?.context != null &&
              find
                  .descendant(
                    of: control,
                    matching: find.byElementPredicate(
                      (e) => e == FocusManager.instance.primaryFocus!.context,
                    ),
                  )
                  .evaluate()
                  .isNotEmpty;
          while (!focused() && guard++ < 60) {
            await t.sendKeyEvent(LogicalKeyboardKey.tab);
          }
          await t.pumpAndSettle();
          expect(focused(), isTrue, reason: 'sign-out reachable by Tab');
          expect(shapeOf().side.color, tokens.focusRing);
          expect(shapeOf().side.width, 2);
        });
      }
    }
  });

  group('destinations equal navEntriesFor', () {
    final en = AppLocalizationsEn();
    String label(NavEntry e, ProfileGroup g) => switch (e) {
      NavEntry.home => en.authHomeTitle,
      NavEntry.cases =>
        g == ProfileGroup.denunciante ? en.navMyCases : en.navAllCases,
      NavEntry.newCase => en.navNewCase,
      NavEntry.profile => en.navProfile,
      NavEntry.adminUsers => en.navUsers,
      NavEntry.adminStats => en.navStats,
      NavEntry.adminSync => en.navSync,
    };

    for (final g in ProfileGroup.values) {
      for (final s in _Size.values) {
        testWidgets('${g.name} [${s.name}]', (t) async {
          await _pump(t, s, ThemeCase.light, group: g);
          final expected = [for (final e in navEntriesFor({g})) label(e, g)];
          final nav = _navFinder(s);
          expect(nav, findsOneWidget);
          final total = switch (s) {
            _Size.compact =>
              t.widgetList(find.byType(NavigationDestination)).length,
            _Size.medium =>
              t.widget<NavigationRail>(nav).destinations.length,
            _Size.expanded =>
              t.widgetList(find.byType(NavigationDrawerDestination)).length,
          };
          expect(total, expected.length + (s == _Size.compact ? 1 : 11));
          // Same labels, same order (by position along the main axis).
          final positions = <double>[];
          for (final l in expected) {
            final f = find.descendant(of: nav, matching: find.text(l));
            expect(f, findsOneWidget, reason: l);
            final c = t.getCenter(f);
            positions.add(s == _Size.compact ? c.dx : c.dy);
          }
          for (var i = 1; i < positions.length; i++) {
            expect(positions[i], greaterThan(positions[i - 1]));
          }
        });
      }
    }
  });

  group('logo follows the effective theme', () {
    String? logoAsset(WidgetTester t) {
      final img = t
          .widgetList<Image>(find.byType(Image))
          .map((i) {
            var p = i.image;
            if (p is ResizeImage) p = p.imageProvider;
            return p is AssetImage ? p.assetName : null;
          })
          .whereType<String>()
          .where((n) => n.contains('assets/logo/'))
          .toList();
      expect(img, isNotEmpty);
      expect(img.toSet().length, 1);
      return img.first;
    }

    for (final s in _Size.values) {
      for (final theme in ThemeCase.values) {
        testWidgets('[${s.name}, ${theme.name}]', (t) async {
          await _pump(t, s, theme);
          expect(logoAsset(t), AppTheme.logoAsset(theme.brightness));
        });
      }
    }

    testWidgets('ThemeMode.light on a dark platform shows the light logo', (
      t,
    ) async {
      await _pump(t, _Size.expanded, ThemeCase.light, platform: Brightness.dark);
      expect(logoAsset(t), AppTheme.lightLogoAsset);
    });
  });
}

