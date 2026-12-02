import 'package:belen_star/core/routing/route_codec.dart';

/// True when [kind] is a Public_Page: reachable without a Session and never
/// showing a map. Matches `publicRoutes` in `guards.dart`.
///
/// The switch is exhaustive with no default branch, so adding a new
/// [RouteKind] fails analysis until it is classified here.
bool isPublicPageRouteKind(RouteKind kind) => switch (kind) {
  RouteKind.portal ||
  RouteKind.publicCase ||
  RouteKind.login ||
  RouteKind.register ||
  RouteKind.forgotPassword ||
  RouteKind.infoHub ||
  RouteKind.infoAbout ||
  RouteKind.infoGuide ||
  RouteKind.infoHowItWorks ||
  RouteKind.infoPrevention ||
  RouteKind.infoSafeSharing ||
  RouteKind.infoResources ||
  RouteKind.infoFaq ||
  RouteKind.infoContact ||
  RouteKind.infoPrivacy ||
  RouteKind.infoTerms => true,
  RouteKind.onboarding ||
  RouteKind.profile ||
  RouteKind.home ||
  RouteKind.cases ||
  RouteKind.caseNew ||
  RouteKind.caseDetail ||
  RouteKind.caseHistory ||
  RouteKind.caseFollowUp ||
  RouteKind.caseEdit ||
  RouteKind.caseMedia ||
  RouteKind.sightingNew ||
  RouteKind.adminUsers ||
  RouteKind.adminStats ||
  RouteKind.adminSync ||
  RouteKind.adminUserStats ||
  RouteKind.notFound => false,
};
