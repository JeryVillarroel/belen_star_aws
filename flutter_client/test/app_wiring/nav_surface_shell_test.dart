// Task 15.7: navigation surface in the rendered shell at compact, medium and
// expanded widths (Req 20.3 to 20.7, 20.23).
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/neutral_scale.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/settings/presentation/language_switch.dart';
import 'package:belen_star/features/settings/presentation/theme_switch.dart';

import '../support/pump_in_themes.dart' show ThemeCase;

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(<Object?>[]),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _NoLocation implements LocationProvider {
  @override
  Future<GeoPoint?> current() async => null;
}

enum _Size {
  compact(400),
  medium(800),
  expanded(1400);

  const _Size(this.width);
  final double width;
}

Future<void> _pump(WidgetTester t, _Size size, ThemeCase theme) async {
  t.view.physicalSize = Size(size.width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final deps = AppDependencies.create(
    store: InMemoryKeyValueStore({
      SettingsCubit.localeKey: 'en',
      SettingsCubit.themeModeKey: theme.mode == ThemeMode.dark
          ? 'dark'
          : 'light',
    }),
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

ThemeData _theme(WidgetTester t) =>
    Theme.of(t.element(find.byType(Scaffold).first));

Finder _nav(_Size s) => switch (s) {
  _Size.compact => find.byType(NavigationBar),
  _Size.medium => find.byType(NavigationRail),
  _Size.expanded => find.byType(NavigationDrawer),
};

Color? _iconColor(Finder icon) {
  final e = icon.evaluate().first;
  return (e.widget as Icon).color ?? IconTheme.of(e).color;
}

void main() {
  for (final s in _Size.values) {
    for (final theme in ThemeCase.values) {
      final tag = '[${s.name}, ${theme.name}]';

      testWidgets('menu background is the nav surface $tag', (t) async {
        await _pump(t, s, theme);
        final th = _theme(t);
        final tokens = th.extension<AppTokens>()!;
        final nav = _nav(s);
        expect(nav, findsOneWidget);
        final navTheme = Theme.of(t.element(nav));
        expect(switch (s) {
          _Size.compact => navTheme.navigationBarTheme.backgroundColor,
          _Size.medium => navTheme.navigationRailTheme.backgroundColor,
          _Size.expanded => navTheme.navigationDrawerTheme.backgroundColor,
        }, tokens.navSurface);
        // A rendered Material (bar, drawer) or colored box (rail) paints it.
        final painted = find.descendant(
          of: nav,
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Material && w.color == tokens.navSurface) ||
                (w is ColoredBox && w.color == tokens.navSurface) ||
                (w is DecoratedBox &&
                    w.decoration is BoxDecoration &&
                    (w.decoration as BoxDecoration).color == tokens.navSurface),
          ),
        );
        final above = find.ancestor(
          of: nav,
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Material && w.color == tokens.navSurface) ||
                (w is ColoredBox && w.color == tokens.navSurface) ||
                (w is DecoratedBox &&
                    w.decoration is BoxDecoration &&
                    (w.decoration as BoxDecoration).color == tokens.navSurface),
          ),
        );
        expect(
          painted.evaluate().isNotEmpty || above.evaluate().isNotEmpty,
          isTrue,
          reason: 'navSurface painted behind the menu',
        );
        if (theme == ThemeCase.light) {
          expect(tokens.navSurface, isNot(th.colorScheme.surface));
        }
      });

      testWidgets('entries use onNavSurface colors $tag', (t) async {
        await _pump(t, s, theme);
        final tokens = _theme(t).extension<AppTokens>()!;
        final nav = _nav(s);
        final selected = find.descendant(
          of: nav,
          matching: find.byIcon(Icons.public),
        );
        final other = find.descendant(
          of: nav,
          matching: find.byIcon(Icons.login),
        );
        expect(_iconColor(selected.first), tokens.onNavSelected);
        expect(_iconColor(other.first), tokens.onNavSurfaceMuted);
        final bg = tokens.navSurface;
        expect(
          contrastRatio(tokens.onNavSurfaceMuted, bg),
          greaterThanOrEqualTo(4.5),
        );
      });

      if (s != _Size.compact) {
        testWidgets('logo plate and pinned switches $tag', (t) async {
          await _pump(t, s, theme);
          final tokens = _theme(t).extension<AppTokens>()!;
          final logo = find.descendant(
            of: _nav(s),
            matching: find.byWidgetPredicate(
              (w) => w is AppLogo && w.onNavSurface,
            ),
          );
          expect(logo, findsOneWidget);
          final plate = find.descendant(
            of: logo,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color == tokens.navLogoPlate,
            ),
          );
          expect(
            plate,
            theme == ThemeCase.light ? findsOneWidget : findsNothing,
          );

          // Pinned language and theme controls inherit readable colors.
          final pinned = s == _Size.medium
              ? [
                  find.byKey(const Key('language-menu')),
                  find.byIcon(Icons.language),
                ]
              : [find.byType(LanguageSwitch), find.byType(ThemeSwitch)];
          for (final f in pinned) {
            if (f.evaluate().isEmpty) {
              expect(s, _Size.medium, reason: 'only the rail may omit one');
              continue;
            }
            final scheme = Theme.of(t.element(f.first)).colorScheme;
            expect(scheme.onSurface, tokens.onNavSurface);
            expect(
              contrastRatio(scheme.onSurface, tokens.navSurface),
              greaterThanOrEqualTo(4.5),
            );
          }
          expect(
            pinned.any((f) => f.evaluate().isNotEmpty),
            isTrue,
            reason: 'pinned switch present',
          );
        });
      }
    }
  }
}
