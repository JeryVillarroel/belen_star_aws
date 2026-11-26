import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/routing/guards.dart';
import 'package:glados/glados.dart';

enum _Cat { public, onboardingOrProfile, needsDenunciante, needsMediaGroup, needsAdmin, sessionOnly }

// Location templates with an independently written classification.
const _locations = <(String, _Cat)>[
  ('/', _Cat.public),
  ('/cases/public/abc', _Cat.public),
  ('/login', _Cat.public),
  ('/login?returnTo=%2Fcases', _Cat.public),
  ('/register', _Cat.public),
  ('/forgot-password', _Cat.public),
  ('/onboarding', _Cat.onboardingOrProfile),
  ('/profile', _Cat.onboardingOrProfile),
  ('/home', _Cat.sessionOnly),
  ('/home?denied=1', _Cat.sessionOnly),
  ('/cases', _Cat.sessionOnly),
  ('/cases/c1', _Cat.sessionOnly),
  ('/cases/c1/history', _Cat.sessionOnly),
  ('/cases/c1/follow-up', _Cat.sessionOnly),
  ('/cases/c1/sightings/new', _Cat.sessionOnly),
  ('/not-found', _Cat.sessionOnly),
  ('/unknown/path', _Cat.sessionOnly),
  ('/cases/new', _Cat.needsDenunciante),
  ('/cases/c1/edit', _Cat.needsDenunciante),
  ('/cases/c1/media', _Cat.needsMediaGroup),
  ('/admin/users', _Cat.needsAdmin),
  ('/admin/stats', _Cat.needsAdmin),
  ('/admin/users/u1/stats', _Cat.needsAdmin),
];

bool _hasGroup(_Cat cat, Set<ProfileGroup> g) {
  switch (cat) {
    case _Cat.needsDenunciante:
      return g.contains(ProfileGroup.denunciante);
    case _Cat.needsMediaGroup:
      return g.contains(ProfileGroup.denunciante) ||
          g.contains(ProfileGroup.administrador) ||
          g.contains(ProfileGroup.policia);
    case _Cat.needsAdmin:
      return g.contains(ProfileGroup.administrador);
    default:
      return true;
  }
}

void main() {
  // Feature: flutter-web-client, Property 4: Route guard decision
  // **Validates: Requirements 6.2, 16.1, 16.2**
  Glados3(
    any.intInRange(0, _locations.length),
    any.intInRange(0, 1 << ProfileGroup.values.length),
    any.intInRange(0, 6),
    ExploreConfig(numRuns: 300),
  ).test('redirect follows public/session/verification/group rules',
      (locIdx, groupMask, stateIdx) {
    final (location, cat) = _locations[locIdx];
    final groups = <ProfileGroup>{
      for (var i = 0; i < ProfileGroup.values.length; i++)
        if (groupMask & (1 << i) != 0) ProfileGroup.values[i],
    };
    // stateIdx: 0 = no session, 1/2 = verified true/false, 3 = unknown (null), 4/5 = more verified/unverified.
    final signedIn = stateIdx != 0;
    final bool? verified = switch (stateIdx) {
      1 || 4 => true,
      2 || 5 => false,
      _ => null,
    };

    final result = decideRedirectFor(
      location,
      signedIn: signedIn,
      groups: groups,
      whatsappVerified: verified,
    );

    String? expected;
    if (cat == _Cat.public) {
      expected = null;
    } else if (!signedIn) {
      // Unknown paths are canonicalised to /not-found before being carried.
      final target = location == '/unknown/path' ? '/not-found' : location;
      expected = '/login?returnTo=${Uri.encodeQueryComponent(target)}';
    } else if (verified == false && cat != _Cat.onboardingOrProfile) {
      expected = '/onboarding';
    } else if (!_hasGroup(cat, groups)) {
      expected = '/home?denied=1';
    } else {
      expected = null;
    }

    if (result != expected) {
      throw StateError('location=$location signedIn=$signedIn verified=$verified '
          'groups=$groups expected=$expected actual=$result');
    }
  });
}
