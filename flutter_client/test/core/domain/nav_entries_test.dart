import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:glados/glados.dart';

final _config = ExploreConfig(numRuns: 150);

Set<ProfileGroup> _groupsFromMask(int mask) => {
      for (var i = 0; i < ProfileGroup.values.length; i++)
        if (mask & (1 << i) != 0) ProfileGroup.values[i],
    };

void main() {
  // Feature: flutter-web-client, Property 3: Navigation entries are the union of group entries
  // Validates: Requirements 3.5, 15.1, 16.3, 16.6
  Glados(any.intInRange(0, 1 << ProfileGroup.values.length), _config).test(
    'navEntriesFor equals union of group entries; admin only for Administrador',
    (mask) {
      final groups = _groupsFromMask(mask);
      final result = navEntriesFor(groups);
      final union = <NavEntry>{
        for (final g in groups) ...navEntriesForGroup(g),
      };

      expect(result.toSet(), union);
      expect(result.length, result.toSet().length);

      final hasAdmin = groups.contains(ProfileGroup.administrador);
      final adminEntries = {
        NavEntry.adminUsers,
        NavEntry.adminStats,
        NavEntry.adminSync,
      };
      expect(result.any(adminEntries.contains), hasAdmin);
    },
  );
}
