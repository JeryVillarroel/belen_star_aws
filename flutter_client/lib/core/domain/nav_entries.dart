import 'package:belen_star/core/domain/profile_group.dart';

/// Navigation destinations of the shell.
enum NavEntry {
  home('/home'),
  cases('/cases'),
  newCase('/cases/new'),
  profile('/profile'),
  adminUsers('/admin/users'),
  adminStats('/admin/stats'),
  adminSync('/admin/sync');

  const NavEntry(this.path);
  final String path;
}

const Map<ProfileGroup, Set<NavEntry>> _groupEntries = {
  ProfileGroup.administrador: {
    NavEntry.home,
    NavEntry.cases,
    NavEntry.profile,
    NavEntry.adminUsers,
    NavEntry.adminStats,
    NavEntry.adminSync,
  },
  ProfileGroup.policia: {NavEntry.home, NavEntry.cases, NavEntry.profile},
  ProfileGroup.denunciante: {
    NavEntry.home,
    NavEntry.cases,
    NavEntry.newCase,
    NavEntry.profile,
  },
  ProfileGroup.reportador: {NavEntry.home, NavEntry.cases, NavEntry.profile},
};

/// Entries of a single group.
Set<NavEntry> navEntriesForGroup(ProfileGroup g) => _groupEntries[g] ?? {};

/// Union of the entries of every group, in [NavEntry] declaration order.
List<NavEntry> navEntriesFor(Set<ProfileGroup> groups) {
  final union = <NavEntry>{};
  for (final g in groups) {
    union.addAll(navEntriesForGroup(g));
  }
  return NavEntry.values.where(union.contains).toList(growable: false);
}
