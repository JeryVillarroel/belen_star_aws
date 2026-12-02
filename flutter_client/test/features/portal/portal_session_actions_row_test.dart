import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/pump_in_themes.dart';

/// Portal guide row with the session buttons (Req 20.27-20.33).
class _Repo implements PortalRepository {
  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) async =>
      const <PublicCase>[];
}

const double _pad = 16; // ListView padding of PortalPage.

late GoRouter _router;

Widget _page({required bool hasSession, TextDirection dir = TextDirection.ltr}) {
  _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SizedBox()),
      GoRoute(path: const AppRoute.login().location, builder: (_, _) => const SizedBox()),
      GoRoute(path: const AppRoute.register().location, builder: (_, _) => const SizedBox()),
    ],
  );
  addTearDown(() => _router.dispose());
  return Directionality(
    textDirection: dir,
    child: InheritedGoRouter(goRouter: _router, child: PortalPage(hasSession: hasSession)),
  );
}

List<BlocProvider> _providers() => [
      BlocProvider<PortalBloc>(create: (_) => PortalBloc(repository: _Repo())),
    ];

Future<void> _settle(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 500));
  expect(t.takeException(), isNull);
}

void main() {
  const keyGuide = Key('portal-guide-link');
  const keyLogin = Key('portal-login');
  const keyRegister = Key('portal-register');

  for (final rtl in [false, true]) {
    for (final width in [320.0, 768.0, 1280.0]) {
      for (final scale in [1.0, 2.0]) {
        testInBothThemes(
          'session row @${width.toInt()}px x$scale ${rtl ? 'rtl' : 'ltr'}',
          () => _page(hasSession: false, dir: rtl ? TextDirection.rtl : TextDirection.ltr),
          size: Size(width, 900),
          textScale: scale,
          providers: _providers,
          settle: false,
          verify: (t, theme) async {
            await _settle(t);
            final g = t.getRect(find.byKey(keyGuide));
            final l = t.getRect(find.byKey(keyLogin));
            final r = t.getRect(find.byKey(keyRegister));
            final start = rtl ? width - _pad : _pad;
            final end = rtl ? _pad : width - _pad;
            double endOf(Rect x) => rtl ? x.left : x.right;
            // Guide starts at the start edge.
            expect(rtl ? g.right : g.left, closeTo(start, 1));
            // The last session button ends at the content end edge.
            expect(endOf(r), closeTo(end, 1));
            // Nothing leaves the content box.
            for (final x in [g, l, r]) {
              expect(x.left, greaterThanOrEqualTo(_pad - 0.5));
              expect(x.right, lessThanOrEqualTo(width - _pad + 0.5));
            }
            final sameLine = (l.center.dy - r.center.dy).abs() <= 2;
            if (sameLine) {
              // Login precedes register in reading order.
              rtl ? expect(l.left, greaterThan(r.right - 0.5)) : expect(r.left, greaterThan(l.right - 0.5));
            } else {
              // Each button on its own line is end-aligned too.
              expect(endOf(l), closeTo(end, 1));
            }
            final oneRow = sameLine && (g.center.dy - r.center.dy).abs() <= 2;
            if (width == 1280 && scale == 1.0) {
              expect(oneRow, isTrue, reason: 'wide width keeps a single row');
            }
            if (!oneRow) {
              // Session buttons sit on a line below the guide.
              expect(l.top, greaterThanOrEqualTo(g.bottom - 0.5));
              expect(r.top, greaterThanOrEqualTo(g.bottom - 0.5));
            }
            // Title row holds only the title, below the row.
            final l10n = AppLocalizations.of(t.element(find.byKey(keyGuide)))!;
            final title = find.text(l10n.portalTitle);
            expect(title, findsOneWidget);
            expect(
              find.descendant(of: find.ancestor(of: title, matching: find.byType(Text)), matching: find.byType(ButtonStyleButton)),
              findsNothing,
            );
            expect(t.getRect(title).top, greaterThanOrEqualTo(g.bottom - 0.5));
          },
        );
      }
    }
  }

  testInBothThemes(
    'with a session there is no login or register, guide stays at the start',
    () => _page(hasSession: true),
    size: const Size(320, 900),
    textScale: 2.0,
    providers: _providers,
    settle: false,
    verify: (t, theme) async {
      await _settle(t);
      expect(find.byKey(keyLogin), findsNothing);
      expect(find.byKey(keyRegister), findsNothing);
      expect(find.byKey(keyGuide), findsOneWidget);
      expect(t.getRect(find.byKey(keyGuide)).left, closeTo(_pad, 1));
    },
  );

  for (final width in [320.0, 1280.0]) {
    testInBothThemes(
      'login and register navigate to /login and /register @${width.toInt()}px',
      () => _page(hasSession: false),
      size: Size(width, 900),
      providers: _providers,
      settle: false,
      verify: (t, theme) async {
        await _settle(t);
        await t.tap(find.byKey(keyLogin));
        await t.pump(const Duration(milliseconds: 500));
        expect(_router.routeInformationProvider.value.uri.path, const AppRoute.login().location);
        _router.go('/');
        await t.pump(const Duration(milliseconds: 500));
        await t.tap(find.byKey(keyRegister));
        await t.pump(const Duration(milliseconds: 500));
        expect(_router.routeInformationProvider.value.uri.path, const AppRoute.register().location);
      },
    );
  }
}
