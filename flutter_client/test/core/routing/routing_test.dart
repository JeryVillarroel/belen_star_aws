import 'dart:convert';

import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/routing/app_router.dart';
import 'package:belen_star/core/routing/guards.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' as ft;
import 'package:glados/glados.dart';

final _config = ExploreConfig(numRuns: 200);

const _idChars = 'abcXYZ019-_ /?#&=%+é中.:@';

extension on Any {
  Generator<String> get id => any.nonEmptyList(any.intInRange(0, _idChars.runes.length)).map(
        (l) {
          final runes = _idChars.runes.toList();
          final s = l.map((i) => String.fromCharCode(runes[i])).join();
          return s == 'new' ? 'new_' : s;
        },
      );

  Generator<AppRoute> get appRoute => any.combine3(any.intInRange(0, 20), any.id, any.id,
        (int k, String id, String rt) {
              final ret = '/cases/${Uri.encodeComponent(rt)}';
              return switch (k) {
                0 => const AppRoute.portal(),
                1 => AppRoute.publicCase(id),
                2 => AppRoute.login(returnTo: ret),
                3 => AppRoute.register(returnTo: ret),
                4 => AppRoute.forgotPassword(returnTo: ret),
                5 => const AppRoute.onboarding(),
                6 => const AppRoute.profile(),
                7 => const AppRoute.home(),
                8 => const AppRoute.home(accessDenied: true),
                9 => const AppRoute.cases(),
                10 => const AppRoute.caseNew(),
                11 => AppRoute.caseDetail(id),
                12 => AppRoute.caseHistory(id),
                13 => AppRoute.caseFollowUp(id),
                14 => AppRoute.caseEdit(id),
                15 => AppRoute.caseMedia(id),
                16 => AppRoute.sightingNew(id),
                17 => const AppRoute.adminUsers(),
                18 => const AppRoute.adminStats(),
                _ => AppRoute.adminUserStats(id),
              };
            });
}

Session _session(String idToken) => Session(
    idToken: idToken, accessToken: 'a', refreshToken: 'r', expiresAt: DateTime.utc(2100));

String _jwt(List<String> groups) {
  String enc(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${enc({'alg': 'none'})}.${enc({'sub': 's', 'cognito:groups': groups})}.sig';
}

String? _redirect(String loc,
        {bool signedIn = true, Set<ProfileGroup> groups = const {}, bool? verified = true}) =>
    decideRedirectFor(loc, signedIn: signedIn, groups: groups, whatsappVerified: verified);

void main() {
  // Feature: flutter-web-client, Property 1: Route codec round trip
  // Validates: Requirements 3.10, 8.9, 16.2
  Glados(any.appRoute, _config).test('parse(format(route)) == route', (route) {
    ft.expect(RouteCodec.parse(RouteCodec.format(route)), route);
  });

  ft.group('route codec', () {
    ft.test('formats the design paths', () {
      ft.expect(const AppRoute.portal().location, '/');
      ft.expect(const AppRoute.publicCase('a1').location, '/cases/public/a1');
      ft.expect(const AppRoute.caseNew().location, '/cases/new');
      ft.expect(const AppRoute.sightingNew('7').location, '/cases/7/sightings/new');
      ft.expect(const AppRoute.adminUserStats('u-1').location, '/admin/users/u-1/stats');
      ft.expect(const AppRoute.home(accessDenied: true).location, '/home?denied=1');
    });

    ft.test('trailing slash and unknown paths', () {
      ft.expect(RouteCodec.parse('/cases/'), const AppRoute.cases());
      ft.expect(RouteCodec.parse('/nope').kind, RouteKind.notFound);
      ft.expect(RouteCodec.parse('/cases//edit').kind, RouteKind.notFound);
    });

    ft.test('rejects unsafe returnTo', () {
      for (final bad in ['https://evil.com', '//evil.com', 'cases', r'/\evil', '']) {
        ft.expect(RouteCodec.sanitizeReturnTo(bad), isNull, reason: bad);
      }
      ft.expect(RouteCodec.parse('/login?returnTo=%2F%2Fevil.com'), const AppRoute.login());
      ft.expect(RouteCodec.afterSignIn('https://evil.com'), '/home');
      ft.expect(RouteCodec.afterSignIn('/cases/9'), '/cases/9');
    });
  });

  ft.group('decideRedirect', () {
    ft.test('public paths are always allowed', () {
      for (final p in ['/', '/cases/public/1', '/login', '/register', '/forgot-password']) {
        ft.expect(_redirect(p, signedIn: false), isNull);
        ft.expect(_redirect(p, verified: false), isNull);
      }
    });

    ft.test('no session sends to login with encoded returnTo', () {
      final r = _redirect('/cases/12/history', signedIn: false)!;
      ft.expect(r, '/login?returnTo=%2Fcases%2F12%2Fhistory');
      final parsed = RouteCodec.parse(r);
      ft.expect(parsed.returnTo, '/cases/12/history');
    });

    ft.test('unverified WhatsApp only reaches onboarding and profile', () {
      ft.expect(_redirect('/onboarding', verified: false), isNull);
      ft.expect(_redirect('/profile', verified: false), isNull);
      ft.expect(_redirect('/home', verified: false), '/onboarding');
      ft.expect(_redirect('/cases/new', verified: false), '/onboarding');
      ft.expect(_redirect('/home', verified: null), isNull);
    });

    ft.test('missing group goes home with access denied', () {
      ft.expect(_redirect('/admin/stats', groups: {ProfileGroup.policia}), '/home?denied=1');
      ft.expect(_redirect('/cases/new', groups: {ProfileGroup.reportador}), '/home?denied=1');
      ft.expect(_redirect('/admin/users', groups: {ProfileGroup.administrador}), isNull);
      ft.expect(_redirect('/cases/new', groups: {ProfileGroup.denunciante}), isNull);
      ft.expect(_redirect('/cases/3', groups: {ProfileGroup.reportador}), isNull);
    });

    ft.test('decideRedirect reads groups from the ID token', () {
      final session = _session(_jwt(['Policia']));
      ft.expect(decideRedirect('/admin/users', session, null), '/home?denied=1');
      ft.expect(decideRedirect('/cases', session, null), isNull);
      ft.expect(decideRedirect('/cases', null, null), '/login?returnTo=%2Fcases');
    });
  });

  ft.group('router', () {
    ft.testWidgets('guards run and builders plug in', (tester) async {
      final router = createAppRouter(
        session: () => null,
        profile: () => null,
        builders: {
          RouteKind.login: (c, r) => Text('login:${r.returnTo}'),
        },
        initialLocation: '/cases/5',
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      ft.expect(ft.find.text('login:/cases/5'), ft.findsOneWidget);

      router.go('/cases/public/9');
      await tester.pumpAndSettle();
      ft.expect(ft.find.byType(PlaceholderPage), ft.findsOneWidget);
    });
  });
}

