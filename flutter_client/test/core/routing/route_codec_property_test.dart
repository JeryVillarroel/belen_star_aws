import 'package:belen_star/core/routing/route_codec.dart';
import 'package:glados/glados.dart';

final _config = ExploreConfig(numRuns: 200);

const _idChars = 'abcXYZ019-_ /?#&=%+é中.:@~!*\'()\$,;';

extension on Any {
  /// Non-empty ids with reserved and non-ASCII characters; `new` is reserved.
  Generator<String> get routeId => any.nonEmptyList(any.intInRange(0, _idChars.runes.length)).map(
        (l) {
          final runes = _idChars.runes.toList();
          final s = l.map((i) => String.fromCharCode(runes[i])).join();
          return s == 'new' ? 'new_' : s;
        },
      );

  /// Safe in-app returnTo paths whose segments and query values need escaping.
  Generator<String> get safeReturnTo => any.combine2(any.routeId, any.routeId, (a, b) {
        return '/cases/${Uri.encodeComponent(a)}?q=${Uri.encodeQueryComponent(b)}';
      });

  Generator<AppRoute> get anyRoute => any.combine3(
        any.intInRange(0, RouteKind.values.length),
        any.routeId,
        any.safeReturnTo,
        (int k, String id, String rt) {
          final kind = RouteKind.values[k];
          return switch (kind) {
            RouteKind.portal => AppRoute.portal(returnTo: rt),
            RouteKind.publicCase => AppRoute.publicCase(id),
            RouteKind.login => AppRoute.login(returnTo: rt),
            RouteKind.register => AppRoute.register(returnTo: rt),
            RouteKind.forgotPassword => AppRoute.forgotPassword(returnTo: rt),
            RouteKind.onboarding => const AppRoute.onboarding(),
            RouteKind.profile => const AppRoute.profile(),
            RouteKind.home => AppRoute.home(accessDenied: id.length.isEven),
            RouteKind.cases => const AppRoute.cases(),
            RouteKind.caseNew => const AppRoute.caseNew(),
            RouteKind.caseDetail => AppRoute.caseDetail(id),
            RouteKind.caseHistory => AppRoute.caseHistory(id),
            RouteKind.caseFollowUp => AppRoute.caseFollowUp(id),
            RouteKind.caseEdit => AppRoute.caseEdit(id),
            RouteKind.caseMedia => AppRoute.caseMedia(id),
            RouteKind.sightingNew => AppRoute.sightingNew(id),
            RouteKind.adminUsers => const AppRoute.adminUsers(),
            RouteKind.adminStats => const AppRoute.adminStats(),
            RouteKind.adminSync => const AppRoute.adminSync(),
            RouteKind.adminUserStats => AppRoute.adminUserStats(id),
            RouteKind.infoHub => const AppRoute.infoHub(),
            RouteKind.infoAbout => const AppRoute.infoAbout(),
            RouteKind.infoGuide => const AppRoute.infoGuide(),
            RouteKind.infoHowItWorks => const AppRoute.infoHowItWorks(),
            RouteKind.infoPrevention => const AppRoute.infoPrevention(),
            RouteKind.infoSafeSharing => const AppRoute.infoSafeSharing(),
            RouteKind.infoResources => const AppRoute.infoResources(),
            RouteKind.infoFaq => const AppRoute.infoFaq(),
            RouteKind.infoContact => const AppRoute.infoContact(),
            RouteKind.infoPrivacy => const AppRoute.infoPrivacy(),
            RouteKind.infoTerms => const AppRoute.infoTerms(),
            RouteKind.notFound => const AppRoute.notFound(),
          };
        },
      );

  /// Strings that must never be accepted as returnTo.
  Generator<String> get unsafeReturnTo => any.combine2(
        any.intInRange(0, 7),
        any.routeId,
        (int k, String s) => switch (k) {
          0 => 'https://$s',
          1 => 'http://evil.com/$s',
          2 => '//evil.com/$s',
          3 => r'/\evil' + s,
          4 => 'javascript:$s',
          5 => 'cases/$s',
          _ => '/ok\n$s',
        },
      );
}

void main() {
  // Feature: flutter-web-client, Property 1: Route codec round trip
  // Validates: Requirements 3.10, 8.9, 16.2
  Glados(any.anyRoute, _config).test('parse(format(route)) == route for every RouteKind', (route) {
    expect(RouteCodec.parse(RouteCodec.format(route)), route);
  });

  // Feature: flutter-web-client, Property 1: Route codec round trip
  Glados(any.anyRoute, _config).test('format is idempotent through normalize', (route) {
    final loc = RouteCodec.format(route);
    expect(RouteCodec.normalize(loc), loc);
  });

  // Feature: flutter-web-client, Property 1: Route codec round trip
  Glados(any.safeReturnTo, _config).test('returnTo encode/decode round trip', (rt) {
    expect(RouteCodec.sanitizeReturnTo(rt), rt);
    final loc = RouteCodec.loginRedirect(RouteCodec.normalize(rt));
    final parsed = RouteCodec.parse(loc);
    expect(parsed.kind, RouteKind.login);
    expect(parsed.returnTo, RouteCodec.normalize(rt));
    expect(RouteCodec.parse(RouteCodec.format(AppRoute.login(returnTo: rt))).returnTo, rt);
    expect(RouteCodec.afterSignIn(rt), rt);
  });

  // Feature: flutter-web-client, Property 1: Route codec round trip
  Glados(any.unsafeReturnTo, _config).test('sanitizeReturnTo rejects external URLs', (bad) {
    expect(RouteCodec.sanitizeReturnTo(bad), isNull);
    expect(RouteCodec.afterSignIn(bad), '/home');
    final encoded = '/login?returnTo=${Uri.encodeQueryComponent(bad)}';
    expect(RouteCodec.parse(encoded), const AppRoute.login());
  });

  // Feature: flutter-web-client, Property 1: Route codec round trip
  Glados(any.routeId, _config).test('parse never throws on arbitrary paths', (s) {
    expect(RouteCodec.parse(s).kind, isA<RouteKind>());
    expect(RouteCodec.parse('/$s').kind, isA<RouteKind>());
  });
}
