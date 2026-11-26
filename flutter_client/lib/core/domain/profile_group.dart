/// Cognito profile groups recognized by the Client.
enum ProfileGroup {
  administrador('Administrador'),
  policia('Policia'),
  denunciante('Denunciante'),
  reportador('Reportador');

  const ProfileGroup(this.claimName);

  /// Name used in the `cognito:groups` claim.
  final String claimName;

  /// Administrador and Policia.
  bool get isStaff => this == administrador || this == policia;

  /// Returns the group for a claim name, or null when not recognized.
  static ProfileGroup? fromClaim(Object? name) {
    if (name is! String) return null;
    for (final g in ProfileGroup.values) {
      if (g.claimName == name) return g;
    }
    return null;
  }

  /// Recognized groups from an arbitrary list of names; ignores unknown values.
  static Set<ProfileGroup> parseAll(Iterable<Object?> names) {
    final out = <ProfileGroup>{};
    for (final n in names) {
      final g = fromClaim(n);
      if (g != null) out.add(g);
    }
    return out;
  }
}

/// The signed-in user as seen by the domain rules.
class Viewer {
  const Viewer({
    required this.sub,
    required this.groups,
    required this.whatsappVerified,
  });

  final String sub;
  final Set<ProfileGroup> groups;
  final bool whatsappVerified;

  bool get isStaff => groups.any((g) => g.isStaff);
}
