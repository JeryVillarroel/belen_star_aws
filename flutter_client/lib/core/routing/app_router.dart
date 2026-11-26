import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/routing/guards.dart';
import 'package:belen_star/core/routing/route_codec.dart';

/// Builds the screen of a route. [route] carries the parsed ids, `returnTo`
/// and the access-denied flag.
typedef AppRouteBuilder = Widget Function(BuildContext context, AppRoute route);

/// Screen shown for routes without a registered builder.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.route});

  final AppRoute route;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(child: Text(route.location, key: const Key('placeholder-location'))),
      );
}

/// Creates the application router.
///
/// [session] and [profile] are read on every navigation; pass [refreshListenable]
/// (for example a `ChangeNotifier` that fires when the auth or onboarding state
/// changes) so guards run again. Feature screens are plugged in through
/// [builders]; routes without one render a [PlaceholderPage].
GoRouter createAppRouter({
  required ValueGetter<Session?> session,
  required ValueGetter<UserProfile?> profile,
  Listenable? refreshListenable,
  Map<RouteKind, AppRouteBuilder> builders = const {},
  String initialLocation = '/',
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  Widget build(BuildContext context, GoRouterState state, RouteKind fallback) {
    final parsed = RouteCodec.parse(state.uri.toString());
    final builder = builders[parsed.kind] ?? builders[fallback];
    return builder?.call(context, parsed) ?? PlaceholderPage(route: parsed);
  }

  return GoRouter(
    initialLocation: initialLocation,
    navigatorKey: navigatorKey,
    refreshListenable: refreshListenable,
    redirect: (context, state) =>
        decideRedirect(state.uri.toString(), session(), profile()),
    errorBuilder: (context, state) =>
        build(context, state, RouteKind.notFound),
    routes: [
      for (final entry in routeTemplates.entries)
        if (entry.key != RouteKind.notFound)
          GoRoute(
            path: entry.value,
            name: entry.key.name,
            builder: (context, state) => build(context, state, entry.key),
          ),
      GoRoute(
        path: routeTemplates[RouteKind.notFound]!,
        name: RouteKind.notFound.name,
        builder: (context, state) => build(context, state, RouteKind.notFound),
      ),
    ],
  );
}
