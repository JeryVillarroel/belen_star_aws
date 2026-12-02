import 'package:equatable/equatable.dart';

/// Every screen path of the Client (Requirements 3.10, 20.4).
enum RouteKind {
  portal,
  publicCase,
  login,
  register,
  forgotPassword,
  onboarding,
  profile,
  home,
  cases,
  caseNew,
  caseDetail,
  caseHistory,
  caseFollowUp,
  caseEdit,
  caseMedia,
  sightingNew,
  adminUsers,
  adminStats,
  adminSync,
  adminUserStats,
  infoHub,
  infoAbout,
  infoGuide,
  infoHowItWorks,
  infoPrevention,
  infoSafeSharing,
  infoResources,
  infoFaq,
  infoContact,
  infoPrivacy,
  infoTerms,
  notFound,
}

/// Path templates, in matching order (`caseNew` before `caseDetail`).
const Map<RouteKind, String> routeTemplates = {
  RouteKind.portal: '/',
  RouteKind.publicCase: '/cases/public/:id',
  RouteKind.login: '/login',
  RouteKind.register: '/register',
  RouteKind.forgotPassword: '/forgot-password',
  RouteKind.onboarding: '/onboarding',
  RouteKind.profile: '/profile',
  RouteKind.home: '/home',
  RouteKind.cases: '/cases',
  RouteKind.caseNew: '/cases/new',
  RouteKind.caseDetail: '/cases/:id',
  RouteKind.caseHistory: '/cases/:id/history',
  RouteKind.caseFollowUp: '/cases/:id/follow-up',
  RouteKind.caseEdit: '/cases/:id/edit',
  RouteKind.caseMedia: '/cases/:id/media',
  RouteKind.sightingNew: '/cases/:id/sightings/new',
  RouteKind.adminUsers: '/admin/users',
  RouteKind.adminStats: '/admin/stats',
  RouteKind.adminSync: '/admin/sync',
  RouteKind.adminUserStats: '/admin/users/:sub/stats',
  RouteKind.infoHub: '/info',
  RouteKind.infoAbout: '/about',
  RouteKind.infoGuide: '/help/missing-person',
  RouteKind.infoHowItWorks: '/how-it-works',
  RouteKind.infoPrevention: '/prevention',
  RouteKind.infoSafeSharing: '/safe-sharing',
  RouteKind.infoResources: '/resources',
  RouteKind.infoFaq: '/faq',
  RouteKind.infoContact: '/contact',
  RouteKind.infoPrivacy: '/privacy',
  RouteKind.infoTerms: '/terms',
  RouteKind.notFound: '/not-found',
};

/// Query parameter that carries the path to open after sign-in.
const String returnToParam = 'returnTo';

/// Query parameter set on the home route after an access denial (Requirement 16.1).
const String accessDeniedParam = 'denied';

/// A parsed application location.
///
/// [caseId] is set for case routes, [userSub] for [RouteKind.adminUserStats].
/// [returnTo] is a sanitized in-app path. [accessDenied] marks the home
/// location reached after a denied navigation.
///
/// The case id `new` is reserved: `/cases/new` always parses as [RouteKind.caseNew].
class AppRoute extends Equatable {
  const AppRoute._(
    this.kind, {
    this.caseId,
    this.userSub,
    this.returnTo,
    this.accessDenied = false,
  });

  const AppRoute.portal({String? returnTo})
    : this._(RouteKind.portal, returnTo: returnTo);
  const AppRoute.publicCase(String id)
    : this._(RouteKind.publicCase, caseId: id);
  const AppRoute.login({String? returnTo})
    : this._(RouteKind.login, returnTo: returnTo);
  const AppRoute.register({String? returnTo})
    : this._(RouteKind.register, returnTo: returnTo);
  const AppRoute.forgotPassword({String? returnTo})
    : this._(RouteKind.forgotPassword, returnTo: returnTo);
  const AppRoute.onboarding() : this._(RouteKind.onboarding);
  const AppRoute.profile() : this._(RouteKind.profile);
  const AppRoute.home({bool accessDenied = false})
    : this._(RouteKind.home, accessDenied: accessDenied);
  const AppRoute.cases() : this._(RouteKind.cases);
  const AppRoute.caseNew() : this._(RouteKind.caseNew);
  const AppRoute.caseDetail(String id)
    : this._(RouteKind.caseDetail, caseId: id);
  const AppRoute.caseHistory(String id)
    : this._(RouteKind.caseHistory, caseId: id);
  const AppRoute.caseFollowUp(String id)
    : this._(RouteKind.caseFollowUp, caseId: id);
  const AppRoute.caseEdit(String id) : this._(RouteKind.caseEdit, caseId: id);
  const AppRoute.caseMedia(String id) : this._(RouteKind.caseMedia, caseId: id);
  const AppRoute.sightingNew(String id)
    : this._(RouteKind.sightingNew, caseId: id);
  const AppRoute.adminUsers() : this._(RouteKind.adminUsers);
  const AppRoute.adminStats() : this._(RouteKind.adminStats);
  const AppRoute.adminSync() : this._(RouteKind.adminSync);
  const AppRoute.adminUserStats(String sub)
    : this._(RouteKind.adminUserStats, userSub: sub);
  const AppRoute.infoHub() : this._(RouteKind.infoHub);
  const AppRoute.infoAbout() : this._(RouteKind.infoAbout);
  const AppRoute.infoGuide() : this._(RouteKind.infoGuide);
  const AppRoute.infoHowItWorks() : this._(RouteKind.infoHowItWorks);
  const AppRoute.infoPrevention() : this._(RouteKind.infoPrevention);
  const AppRoute.infoSafeSharing() : this._(RouteKind.infoSafeSharing);
  const AppRoute.infoResources() : this._(RouteKind.infoResources);
  const AppRoute.infoFaq() : this._(RouteKind.infoFaq);
  const AppRoute.infoContact() : this._(RouteKind.infoContact);
  const AppRoute.infoPrivacy() : this._(RouteKind.infoPrivacy);
  const AppRoute.infoTerms() : this._(RouteKind.infoTerms);
  const AppRoute.notFound() : this._(RouteKind.notFound);

  final RouteKind kind;
  final String? caseId;
  final String? userSub;
  final String? returnTo;
  final bool accessDenied;

  /// Copy with a different [returnTo] (null clears it).
  AppRoute withReturnTo(String? value) => AppRoute._(
    kind,
    caseId: caseId,
    userSub: userSub,
    returnTo: value,
    accessDenied: accessDenied,
  );

  /// URL (path and query) of this route. Identifiers are percent-encoded.
  String get location => RouteCodec.format(this);

  @override
  List<Object?> get props => [kind, caseId, userSub, returnTo, accessDenied];

  @override
  String toString() => 'AppRoute($location)';
}

/// Pure conversion between locations and [AppRoute].
class RouteCodec {
  const RouteCodec._();

  static const int _maxReturnToLength = 2048;

  /// Formats [route] as `path[?query]`.
  static String format(AppRoute route) {
    final segments = _segmentsOf(route);
    final path = segments.isEmpty
        ? '/'
        : '/${segments.map(Uri.encodeComponent).join('/')}';
    final query = <String, String>{};
    final rt = sanitizeReturnTo(route.returnTo);
    if (rt != null) query[returnToParam] = rt;
    if (route.accessDenied) query[accessDeniedParam] = '1';
    if (query.isEmpty) return path;
    return '$path?${Uri(queryParameters: query).query}';
  }

  /// Parses a location (path with optional query or fragment, or a full URL).
  /// Never throws; unrecognized or malformed input yields [RouteKind.notFound].
  static AppRoute parse(String location) {
    final Uri uri;
    final List<String> segs;
    final Map<String, String> params;
    try {
      uri = Uri.parse(location);
      segs = List<String>.of(uri.pathSegments);
      params = uri.queryParameters;
    } on FormatException {
      // Malformed percent-encoding (e.g. `%aa`) throws when decoding.
      return const AppRoute.notFound();
    }
    if (segs.isNotEmpty && segs.last.isEmpty) segs.removeLast();
    if (segs.any((s) => s.isEmpty)) return const AppRoute.notFound();

    final returnTo = sanitizeReturnTo(params[returnToParam]);
    final denied = params[accessDeniedParam] == '1';

    switch (segs.length) {
      case 0:
        return AppRoute.portal(returnTo: returnTo);
      case 1:
        switch (segs[0]) {
          case 'login':
            return AppRoute.login(returnTo: returnTo);
          case 'register':
            return AppRoute.register(returnTo: returnTo);
          case 'forgot-password':
            return AppRoute.forgotPassword(returnTo: returnTo);
          case 'onboarding':
            return const AppRoute.onboarding();
          case 'profile':
            return const AppRoute.profile();
          case 'home':
            return AppRoute.home(accessDenied: denied);
          case 'cases':
            return const AppRoute.cases();
          case 'info':
            return const AppRoute.infoHub();
          case 'about':
            return const AppRoute.infoAbout();
          case 'how-it-works':
            return const AppRoute.infoHowItWorks();
          case 'prevention':
            return const AppRoute.infoPrevention();
          case 'safe-sharing':
            return const AppRoute.infoSafeSharing();
          case 'resources':
            return const AppRoute.infoResources();
          case 'faq':
            return const AppRoute.infoFaq();
          case 'contact':
            return const AppRoute.infoContact();
          case 'privacy':
            return const AppRoute.infoPrivacy();
          case 'terms':
            return const AppRoute.infoTerms();
        }
      case 2:
        if (segs[0] == 'help' && segs[1] == 'missing-person') {
          return const AppRoute.infoGuide();
        }
        if (segs[0] == 'cases') {
          return segs[1] == 'new'
              ? const AppRoute.caseNew()
              : AppRoute.caseDetail(segs[1]);
        }
        if (segs[0] == 'admin') {
          if (segs[1] == 'users') return const AppRoute.adminUsers();
          if (segs[1] == 'stats') return const AppRoute.adminStats();
          if (segs[1] == 'sync') return const AppRoute.adminSync();
        }
      case 3:
        if (segs[0] == 'cases') {
          if (segs[1] == 'public') return AppRoute.publicCase(segs[2]);
          switch (segs[2]) {
            case 'history':
              return AppRoute.caseHistory(segs[1]);
            case 'follow-up':
              return AppRoute.caseFollowUp(segs[1]);
            case 'edit':
              return AppRoute.caseEdit(segs[1]);
            case 'media':
              return AppRoute.caseMedia(segs[1]);
          }
        }
      case 4:
        if (segs[0] == 'admin' && segs[1] == 'users' && segs[3] == 'stats') {
          return AppRoute.adminUserStats(segs[2]);
        }
        if (segs[0] == 'cases' && segs[2] == 'sightings' && segs[3] == 'new') {
          return AppRoute.sightingNew(segs[1]);
        }
    }
    return const AppRoute.notFound();
  }

  /// `/login?returnTo=<encoded location>` for a protected [location] (Requirements 8.9, 16.2).
  static String loginRedirect(String location) {
    final target = sanitizeReturnTo(normalize(location));
    return format(AppRoute.login(returnTo: target));
  }

  /// Path and query of [location] in canonical form, without fragment or host.
  static String normalize(String location) => format(parse(location));

  /// Returns [value] when it is a safe in-app path, otherwise null.
  /// Rejects absolute URLs, protocol-relative `//host`, backslashes and control characters,
  /// so a crafted `returnTo` cannot send the user to another origin.
  static String? sanitizeReturnTo(String? value) {
    if (value == null || value.isEmpty || value.length > _maxReturnToLength) {
      return null;
    }
    if (!value.startsWith('/') || value.startsWith('//')) return null;
    if (value.contains('\\')) return null;
    if (value.runes.any((r) => r < 0x20 || r == 0x7f)) return null;
    try {
      final uri = Uri.parse(value);
      if (uri.hasScheme || uri.hasAuthority) return null;
    } on FormatException {
      return null;
    }
    return value;
  }

  /// Target to open after sign-in: the sanitized [returnTo] or the home route.
  static String afterSignIn(String? returnTo) =>
      sanitizeReturnTo(returnTo) ?? format(const AppRoute.home());

  static List<String> _segmentsOf(AppRoute r) {
    final id = r.caseId ?? '';
    switch (r.kind) {
      case RouteKind.portal:
        return const [];
      case RouteKind.publicCase:
        return ['cases', 'public', id];
      case RouteKind.login:
        return const ['login'];
      case RouteKind.register:
        return const ['register'];
      case RouteKind.forgotPassword:
        return const ['forgot-password'];
      case RouteKind.onboarding:
        return const ['onboarding'];
      case RouteKind.profile:
        return const ['profile'];
      case RouteKind.home:
        return const ['home'];
      case RouteKind.cases:
        return const ['cases'];
      case RouteKind.caseNew:
        return const ['cases', 'new'];
      case RouteKind.caseDetail:
        return ['cases', id];
      case RouteKind.caseHistory:
        return ['cases', id, 'history'];
      case RouteKind.caseFollowUp:
        return ['cases', id, 'follow-up'];
      case RouteKind.caseEdit:
        return ['cases', id, 'edit'];
      case RouteKind.caseMedia:
        return ['cases', id, 'media'];
      case RouteKind.sightingNew:
        return ['cases', id, 'sightings', 'new'];
      case RouteKind.adminUsers:
        return const ['admin', 'users'];
      case RouteKind.adminStats:
        return const ['admin', 'stats'];
      case RouteKind.adminSync:
        return const ['admin', 'sync'];
      case RouteKind.adminUserStats:
        return ['admin', 'users', r.userSub ?? '', 'stats'];
      case RouteKind.infoHub:
        return const ['info'];
      case RouteKind.infoAbout:
        return const ['about'];
      case RouteKind.infoGuide:
        return const ['help', 'missing-person'];
      case RouteKind.infoHowItWorks:
        return const ['how-it-works'];
      case RouteKind.infoPrevention:
        return const ['prevention'];
      case RouteKind.infoSafeSharing:
        return const ['safe-sharing'];
      case RouteKind.infoResources:
        return const ['resources'];
      case RouteKind.infoFaq:
        return const ['faq'];
      case RouteKind.infoContact:
        return const ['contact'];
      case RouteKind.infoPrivacy:
        return const ['privacy'];
      case RouteKind.infoTerms:
        return const ['terms'];
      case RouteKind.notFound:
        return const ['not-found'];
    }
  }
}
