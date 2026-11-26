import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/app_wiring/route_builders.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/branding/app_name_sync.dart';
import 'package:belen_star/core/branding/app_title.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/routing/app_router.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/presentation/inactivity_guard.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Minimum time a failure message stays visible (Req 3.x, 4.x).
const Duration kSnackBarDuration = Duration(seconds: 5);

/// Shows [message] in the global snackbar for at least 4 seconds.
void showFailureSnackBar(ScaffoldMessengerState? messenger, String message) {
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: kSnackBarDuration));
}

/// Root widget: providers, router with guards, theme, locale and the global
/// wrappers (application name sync, inactivity guard, snackbars).
class App extends StatefulWidget {
  const App({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final ChangeNotifier _routerRefresh = _Refresh();

  late final SettingsCubit _settings;
  late final AuthBloc _auth;
  late OnboardingBloc _onboarding;
  GoRouter? _router;

  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<UserProfile?>? _onboardingSub;
  StreamSubscription<Session?>? _expirySub;

  AppDependencies get _deps => widget.dependencies;

  @override
  void initState() {
    super.initState();
    _settings = SettingsCubit(_deps.store)..load();
    _auth = AuthBloc(_deps.auth)..add(const AppStarted());
    _onboarding = OnboardingBloc(repository: _deps.users);
    _listenOnboarding();
    _authSub = _auth.stream.listen(_onAuthChanged);
    // Only a failed refresh emits `null` here (sign out does not).
    _expirySub = _deps.auth.sessionChanges.listen((s) {
      if (s == null) _onSessionExpired();
    });
  }

  void _listenOnboarding() {
    _onboardingSub = _onboarding.stream
        .map((s) => s.profile)
        .distinct()
        .listen((_) => (_routerRefresh as _Refresh).fire());
  }

  void _onAuthChanged(AuthState s) {
    if (s is Authenticated) {
      _onboarding.add(const ProfileRequested());
    } else if (s is Unauthenticated && _onboarding.state.profile != null) {
      // Drop the previous user's profile.
      unawaited(_onboardingSub?.cancel());
      final old = _onboarding;
      setState(() => _onboarding = OnboardingBloc(repository: _deps.users));
      _listenOnboarding();
      unawaited(old.close());
    }
    (_routerRefresh as _Refresh).fire();
  }

  void _onSessionExpired() {
    final l10n = _currentL10n();
    if (l10n != null) {
      showFailureSnackBar(_messengerKey.currentState, l10n.sessionExpiredMessage);
    }
    final router = _router;
    if (router == null) return;
    final location = router.routeInformationProvider.value.uri.toString();
    if (RouteCodec.parse(location).kind == RouteKind.login) return;
    router.go(RouteCodec.loginRedirect(location));
  }

  AppLocalizations? _currentL10n() {
    final ctx = _navigatorKey.currentContext;
    return ctx == null ? null : AppLocalizations.of(ctx);
  }

  Session? _session() {
    final s = _auth.state;
    return s is Authenticated ? s.session : null;
  }

  UserProfile? _profile() {
    final s = _auth.state;
    final p = _onboarding.state.profile;
    return (s is Authenticated && p != null && p.userSub == s.sub) ? p : null;
  }

  GoRouter _ensureRouter() => _router ??= createAppRouter(
        session: _session,
        profile: _profile,
        refreshListenable: _routerRefresh,
        builders: buildRouteBuilders(_deps),
        navigatorKey: _navigatorKey,
      );

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    unawaited(_onboardingSub?.cancel());
    unawaited(_expirySub?.cancel());
    _router?.dispose();
    _routerRefresh.dispose();
    unawaited(_settings.close());
    unawaited(_auth.close());
    unawaited(_onboarding.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = _deps;
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<UsersRepository>.value(value: d.users),
        RepositoryProvider<CasesRepository>.value(value: d.cases),
        RepositoryProvider<CaseRegistrationRepository>.value(
            value: d.caseRegistration),
        RepositoryProvider<CaseMapRepository>.value(value: d.caseMap),
        RepositoryProvider<SightingsRepository>.value(value: d.sightings),
        RepositoryProvider<PublishRepository>.value(value: d.publish),
        RepositoryProvider<AdminRepository>.value(value: d.admin),
        RepositoryProvider<PortalRepository>.value(value: d.portal),
        RepositoryProvider<MediaUploader>.value(value: d.mediaUploader),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>.value(value: _settings),
          BlocProvider<AuthBloc>.value(value: _auth),
          BlocProvider<OnboardingBloc>.value(value: _onboarding),
        ],
        child: BlocBuilder<SettingsCubit, SettingsState>(
          builder: (context, settings) =>
              BlocBuilder<AuthBloc, AuthState>(
            buildWhen: (a, b) => (a is AuthUnknown) != (b is AuthUnknown),
            builder: (context, auth) =>
                _buildApp(settings, restoring: auth is AuthUnknown),
          ),
        ),
      ),
    );
  }

  Widget _buildApp(SettingsState settings, {required bool restoring}) {
    final disableAnimations = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    final themeDuration =
        disableAnimations ? Duration.zero : AppMotion.themeSwitch;
    const delegates = <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ];
    // While the stored Session is being restored, show a neutral splash so a
    // deep link is not sent to the login screen first.
    if (restoring) {
      return MaterialApp(
        scaffoldMessengerKey: _messengerKey,
        onGenerateTitle: appTitleGenerator,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: settings.themeMode,
        locale: settings.locale,
        supportedLocales: SettingsCubit.supportedLocales,
        localizationsDelegates: delegates,
        debugShowCheckedModeBanner: false,
        home: const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    return MaterialApp.router(
      scaffoldMessengerKey: _messengerKey,
      routerConfig: _ensureRouter(),
      onGenerateTitle: appTitleGenerator,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      themeAnimationDuration: themeDuration,
      locale: settings.locale,
      supportedLocales: SettingsCubit.supportedLocales,
      localizationsDelegates: delegates,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AppNameSync(
        metadata: _deps.browserMetadata,
        child: InactivityGuard(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// [ChangeNotifier] that GoRouter listens to so guards run again after auth
/// or profile changes.
class _Refresh extends ChangeNotifier {
  void fire() => notifyListeners();
}
