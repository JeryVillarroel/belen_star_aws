import 'package:belen_star/core/routing/route_codec.dart';

/// Where the report-a-sighting action leads (Req 8.9).
///
/// With a Session it opens the sighting form. Without one it opens the login
/// screen with `returnTo` set to the sighting form, so the user returns to it
/// after signing in.
String reportSightingLocation({required bool hasSession, required String caseId}) {
  final String form = AppRoute.sightingNew(caseId).location;
  return hasSession ? form : RouteCodec.loginRedirect(form);
}
