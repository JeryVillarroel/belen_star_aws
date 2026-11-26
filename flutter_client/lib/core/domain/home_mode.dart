import 'profile_group.dart';

/// Single mode of the Home, derived from the viewer groups.
enum HomeMode { staff, reporter, complainant, none }

/// Selects the Home mode with the order staff, reporter, complainant, none.
HomeMode homeModeFor(Set<ProfileGroup> groups) {
  if (groups.any((g) => g.isStaff)) return HomeMode.staff;
  if (groups.contains(ProfileGroup.reportador)) return HomeMode.reporter;
  if (groups.contains(ProfileGroup.denunciante)) return HomeMode.complainant;
  return HomeMode.none;
}

/// True when `GET /cases` returns all cases for these groups (server rule).
///
/// Kept next to [homeModeFor] as the oracle for the property that both agree.
bool serverGrantsAllCases(Set<ProfileGroup> groups) =>
    groups.any((g) => g.isStaff || g == ProfileGroup.reportador);
