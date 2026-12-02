import 'package:belen_star/core/auth/jwt.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/routing/route_codec.dart';

/// Paths open to everyone, with or without a Session.
const Set<RouteKind> publicRoutes = {
  RouteKind.portal,
  RouteKind.publicCase,
  RouteKind.login,
  RouteKind.register,
  RouteKind.forgotPassword,
  RouteKind.infoHub,
  RouteKind.infoAbout,
  RouteKind.infoGuide,
  RouteKind.infoHowItWorks,
  RouteKind.infoPrevention,
  RouteKind.infoSafeSharing,
  RouteKind.infoResources,
  RouteKind.infoFaq,
  RouteKind.infoContact,
  RouteKind.infoPrivacy,
  RouteKind.infoTerms,
};

/// Paths allowed while the WhatsApp number is not verified (Requirement 6.2).
const Set<RouteKind> unverifiedAllowedRoutes = {
  RouteKind.onboarding,
  RouteKind.profile,
};

/// Groups of which the user needs at least one. Routes absent from the map
/// need only a Session.
const Map<RouteKind, Set<ProfileGroup>> requiredGroups = {
  RouteKind.caseNew: {ProfileGroup.denunciante},
  RouteKind.caseEdit: {ProfileGroup.denunciante},
  RouteKind.caseMedia: {
    ProfileGroup.denunciante,
    ProfileGroup.administrador,
    ProfileGroup.policia,
  },
  RouteKind.adminUsers: {ProfileGroup.administrador},
  RouteKind.adminStats: {ProfileGroup.administrador},
  RouteKind.adminSync: {ProfileGroup.administrador},
  RouteKind.adminUserStats: {ProfileGroup.administrador},
};

bool isPublicRoute(RouteKind kind) => publicRoutes.contains(kind);

/// Whether a user with [groups] satisfies the group requirement of [kind].
bool hasRequiredGroup(RouteKind kind, Set<ProfileGroup> groups) {
  final required = requiredGroups[kind];
  return required == null || groups.any(required.contains);
}

/// Pure redirect rule (Requirements 6.2, 8.9, 16.1, 16.2). Returns the location to
/// go to, or null to allow [location].
///
/// [profile] is null while `GET /users/me` has not completed: the onboarding rule
/// is then skipped and applied once the profile arrives.
String? decideRedirect(
  String location,
  Session? session,
  UserProfile? profile,
) => decideRedirectFor(
  location,
  signedIn: session != null,
  groups: session == null ? const {} : Jwt.groupsOf(session.idToken),
  whatsappVerified: profile?.whatsappVerified,
);

/// Same rule with already-resolved inputs.
String? decideRedirectFor(
  String location, {
  required bool signedIn,
  Set<ProfileGroup> groups = const {},
  bool? whatsappVerified,
}) {
  final route = RouteCodec.parse(location);
  final kind = route.kind;

  // 1. Public paths.
  if (isPublicRoute(kind)) return null;

  // 2. No Session on a protected path.
  if (!signedIn) return RouteCodec.loginRedirect(location);

  // 3. Unverified WhatsApp: only onboarding and profile.
  if (whatsappVerified == false && !unverifiedAllowedRoutes.contains(kind)) {
    return RouteCodec.format(const AppRoute.onboarding());
  }

  // 4. Missing group: home with the access-denied flag.
  if (!hasRequiredGroup(kind, groups)) {
    return RouteCodec.format(const AppRoute.home(accessDenied: true));
  }

  // 5. Allow.
  return null;
}
