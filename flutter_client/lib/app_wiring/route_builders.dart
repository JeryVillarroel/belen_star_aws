import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/app_wiring/app_shell.dart';
import 'package:belen_star/app_wiring/case_media_page.dart';
import 'package:belen_star/app_wiring/url_opener.dart';
import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/routing/app_router.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/admin/presentation/admin_stats_screen.dart';
import 'package:belen_star/features/admin/presentation/admin_users_screen.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/presentation/forgot_password_screen.dart';
import 'package:belen_star/features/auth/presentation/home_screen.dart';
import 'package:belen_star/features/auth/presentation/login_screen.dart';
import 'package:belen_star/features/auth/presentation/register_screen.dart';
import 'package:belen_star/features/case_form/presentation/case_form_screen.dart';
import 'package:belen_star/features/case_map/presentation/case_follow_up_screen.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_detail_screen.dart';
import 'package:belen_star/features/cases/presentation/case_edit_screen.dart';
import 'package:belen_star/features/cases/presentation/case_list_screen.dart';
import 'package:belen_star/features/home/bloc/home_bloc.dart';
import 'package:belen_star/features/info/bloc/info_content_cubit.dart';
import 'package:belen_star/features/info/data/info_content_repository.dart';
import 'package:belen_star/features/info/presentation/about_page.dart';
import 'package:belen_star/features/info/presentation/guide_page.dart';
import 'package:belen_star/features/info/presentation/how_it_works_page.dart';
import 'package:belen_star/features/info/presentation/pages/contact_page.dart';
import 'package:belen_star/features/info/presentation/pages/faq_page.dart';
import 'package:belen_star/features/info/presentation/pages/info_hub_page.dart';
import 'package:belen_star/features/info/presentation/pages/prevention_page.dart';
import 'package:belen_star/features/info/presentation/pages/privacy_page.dart';
import 'package:belen_star/features/info/presentation/pages/resources_page.dart';
import 'package:belen_star/features/info/presentation/pages/safe_sharing_page.dart';
import 'package:belen_star/features/info/presentation/pages/terms_page.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/features/onboarding/presentation/onboarding_screen.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/features/profile/bloc/profile_bloc.dart';
import 'package:belen_star/features/profile/presentation/profile_screen.dart';
import 'package:belen_star/features/publish/bloc/publish_bloc.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';
import 'package:belen_star/features/publish/presentation/publish_section.dart';
import 'package:belen_star/features/sightings/bloc/sighting_form_bloc.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';
import 'package:belen_star/features/sightings/presentation/sighting_form_screen.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Builds the screen of every route, each with the blocs it needs.
///
/// Repositories come from the ambient `RepositoryProvider`s, the auth and
/// onboarding blocs from the app-level providers.
Map<RouteKind, AppRouteBuilder> buildRouteBuilders(AppDependencies deps) {
  Widget shell(AppRoute route, Widget child) =>
      AppShell(route: route, child: child);

  return <RouteKind, AppRouteBuilder>{
    RouteKind.portal: (context, route) => shell(
          route,
          BlocProvider(
            create: (c) => PortalBloc(repository: deps.portal),
            child: BlocSelector<AuthBloc, AuthState, bool>(
              selector: (s) => s is Authenticated,
              builder: (context, has) => PortalPage(hasSession: has),
            ),
          ),
        ),
    RouteKind.publicCase: (context, route) => shell(
          route,
          BlocProvider(
            create: (c) => PortalBloc(repository: deps.portal),
            child: BlocSelector<AuthBloc, AuthState, bool>(
              selector: (s) => s is Authenticated,
              builder: (context, has) => PortalCaseDetailPage(
                caseId: route.caseId ?? '',
                hasSession: has,
              ),
            ),
          ),
        ),
    RouteKind.login: (context, route) =>
        shell(route, LoginScreen(returnTo: route.returnTo)),
    RouteKind.register: (context, route) =>
        shell(route, const RegisterScreen()),
    RouteKind.forgotPassword: (context, route) =>
        shell(route, const ForgotPasswordScreen()),
    RouteKind.onboarding: (context, route) =>
        shell(route, const OnboardingScreen()),
    RouteKind.profile: (context, route) => shell(
          route,
          BlocProvider(
            create: (c) => ProfileBloc(
              repository: deps.users,
              initialProfile: c.read<OnboardingBloc>().state.profile,
            ),
            child: BlocListener<ProfileBloc, ProfileState>(
              listenWhen: (a, b) => a.profile != b.profile && b.profile != null,
              // Keep the profile the router guards read in sync with saves.
              listener: (context, s) {
                final onboarding = context.read<OnboardingBloc>();
                if (onboarding.state.profile != s.profile) {
                  onboarding.add(const ProfileRequested());
                }
              },
              child: const ProfileScreen(),
            ),
          ),
        ),
    RouteKind.home: (context, route) => shell(
          route,
          _AccessDeniedNotice(
            show: route.accessDenied,
            child: _ViewerBuilder(
              builder: (context, viewer, _) => BlocProvider(
                key: ValueKey('home-${viewer.sub}'),
                create: (c) => HomeBloc(
                  casesRepository: c.read<CasesRepository>(),
                  portalRepository: deps.portal,
                )..add(HomeStarted(viewer)),
                child: HomeScreen(viewer: viewer),
              ),
            ),
          ),
        ),
    RouteKind.cases: (context, route) => shell(
          route,
          CaseListScreen(
            onOpenCase: (id) => context.go(AppRoute.caseDetail(id).location),
          ),
        ),
    RouteKind.caseNew: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, profile) => CaseRegistrationScreen(
              repository: deps.caseRegistration,
              viewer: viewer,
              profile: profile,
            ),
          ),
        ),
    RouteKind.caseDetail: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, _) => CaseDetailScreen(
              key: ValueKey('case-detail-${route.caseId}'),
              caseId: route.caseId ?? '',
              viewer: viewer,
              onBackToList: () => context.go(const AppRoute.cases().location),
              mapSlotBuilder: _detailSlot,
            ),
          ),
        ),
    RouteKind.caseHistory: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, _) => CaseDetailScreen(
              key: ValueKey('case-history-${route.caseId}'),
              caseId: route.caseId ?? '',
              viewer: viewer,
              showHistoryOnOpen: true,
              onBackToList: () => context.go(const AppRoute.cases().location),
              mapSlotBuilder: _detailSlot,
            ),
          ),
        ),
    RouteKind.caseFollowUp: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, _) => CaseFollowUpScreen(
              key: ValueKey('case-follow-up-${route.caseId}'),
              caseId: route.caseId ?? '',
              viewer: viewer,
              onBackToCase: () => context
                  .go(AppRoute.caseDetail(route.caseId ?? '').location),
            ),
          ),
        ),
    RouteKind.caseEdit: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, _) =>
                _CaseEditRoute(caseId: route.caseId ?? '', viewer: viewer),
          ),
        ),
    RouteKind.caseMedia: (context, route) =>
        shell(route, CaseMediaPage(caseId: route.caseId ?? '')),
    RouteKind.sightingNew: (context, route) => shell(
          route,
          _ViewerBuilder(
            builder: (context, viewer, profile) => MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (c) => SightingFormBloc(
                    repository: c.read<SightingsRepository>(),
                    caseId: route.caseId ?? '',
                    profile: profile,
                  ),
                ),
                BlocProvider(
                  create: (c) => MediaUploadBloc(
                    uploader: c.read<MediaUploader>(),
                    kind: MediaKind.sighting,
                  ),
                ),
              ],
              child: const SightingFormScreen(),
            ),
          ),
        ),
    RouteKind.adminUsers: (context, route) => shell(
          route,
          AdminUsersScreen(
            onOpenUserStats: (sub) =>
                context.go(AppRoute.adminUserStats(sub).location),
          ),
        ),
    RouteKind.adminStats: (context, route) =>
        shell(route, const AdminStatsScreen()),
    RouteKind.adminUserStats: (context, route) =>
        shell(route, AdminStatsScreen(userSub: route.userSub)),
    RouteKind.infoHub: (context, route) => shell(route, const InfoHubPage()),
    RouteKind.infoAbout: (context, route) => shell(route, const AboutPage()),
    RouteKind.infoGuide: (context, route) => shell(route, const GuidePage()),
    RouteKind.infoHowItWorks: (context, route) =>
        shell(route, const HowItWorksPage()),
    RouteKind.infoPrevention: (context, route) =>
        shell(route, const PreventionPage()),
    RouteKind.infoSafeSharing: (context, route) =>
        shell(route, const SafeSharingPage()),
    RouteKind.infoResources: (context, route) => shell(
          route,
          _InfoContentScope(
              repository: deps.infoContent, child: const ResourcesPage()),
        ),
    RouteKind.infoFaq: (context, route) => shell(route, const FaqPage()),
    RouteKind.infoContact: (context, route) => shell(
          route,
          _InfoContentScope(
              repository: deps.infoContent, child: const ContactPage()),
        ),
    RouteKind.infoPrivacy: (context, route) =>
        shell(route, const PrivacyPage()),
    RouteKind.infoTerms: (context, route) => shell(route, const TermsPage()),
    RouteKind.notFound: (context, route) => shell(route, const _NotFound()),
  };
}

/// Content of the case detail slot: links to the follow-up (Case_Map) and the
/// media screens, plus the publish actions (Req 9, 12, 14).
Widget _detailSlot(
    BuildContext context, CaseRecord record, CaseCapabilities caps) {
  final l10n = AppLocalizations.of(context)!;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const Key('open-follow-up'),
            onPressed: () =>
                context.go(AppRoute.caseFollowUp(record.caseId).location),
            icon: const Icon(Icons.map_outlined),
            label: Text(l10n.mapFollowUpTitle),
          ),
          if (caps.canUpload)
            OutlinedButton.icon(
              key: const Key('open-media'),
              onPressed: () =>
                  context.go(AppRoute.caseMedia(record.caseId).location),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(l10n.mediaScreenTitle),
            ),
        ],
      ),
      if (caps.canPosterReport || caps.canPublish) ...[
        const SizedBox(height: 16),
        BlocProvider(
          key: ValueKey('publish-${record.caseId}'),
          create: (c) => PublishBloc(
            repository: c.read<PublishRepository>(),
            caseId: record.caseId,
            capabilities: caps,
            initialResults: record.publishResults ?? const {},
            languageCode: () =>
                c.read<SettingsCubit>().state.locale.languageCode,
          ),
          child: PublishSection(
            capabilities: caps,
            onOpenUrl: openExternalUrl,
            onDownloadUrl: openExternalUrl,
          ),
        ),
      ],
    ],
  );
}

/// Builds the [Viewer] of the signed-in user and the own profile (null until
/// `GET /users/me` completes). Renders nothing without a Session.
class _ViewerBuilder extends StatelessWidget {
  const _ViewerBuilder({required this.builder});

  final Widget Function(BuildContext context, Viewer viewer, UserProfile? profile)
      builder;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, auth) {
        if (auth is! Authenticated) return const SizedBox.shrink();
        return BlocBuilder<OnboardingBloc, OnboardingState>(
          buildWhen: (a, b) => a.profile != b.profile,
          builder: (context, onboarding) {
            final profile = onboarding.profile?.userSub == auth.sub
                ? onboarding.profile
                : null;
            return builder(
              context,
              Viewer(
                sub: auth.sub,
                groups: auth.groups,
                whatsappVerified: profile?.whatsappVerified ?? false,
              ),
              profile,
            );
          },
        );
      },
    );
  }
}

/// Edit route: loads the case, then shows the edit form (Req 11).
class _CaseEditRoute extends StatelessWidget {
  const _CaseEditRoute({required this.caseId, required this.viewer});

  final String caseId;
  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocProvider(
      key: ValueKey('case-edit-$caseId'),
      create: (c) => CaseDetailBloc(c.read<CasesRepository>(), viewer)
        ..add(CaseDetailOpened(caseId)),
      child: BlocConsumer<CaseDetailBloc, CaseDetailState>(
        listenWhen: (a, b) =>
            a.noticeId != b.noticeId && b.notice == CaseDetailNotice.edited,
        listener: (context, s) =>
            context.go(AppRoute.caseDetail(caseId).location),
        builder: (context, s) {
          final record = s.record;
          if (s.status == CaseDetailStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (record == null || !(s.capabilities?.canEdit ?? false)) {
            return Center(
              child: TextButton(
                onPressed: () =>
                    context.go(AppRoute.caseDetail(caseId).location),
                child: Text(l10n.casesNotAvailable),
              ),
            );
          }
          return CaseEditScreen(record: record);
        },
      ),
    );
  }
}

/// Shows the access-denied message once when the home route carries the flag
/// (Req 16.1).
class _AccessDeniedNotice extends StatefulWidget {
  const _AccessDeniedNotice({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  State<_AccessDeniedNotice> createState() => _AccessDeniedNoticeState();
}

class _AccessDeniedNoticeState extends State<_AccessDeniedNotice> {
  @override
  void initState() {
    super.initState();
    if (widget.show) _notify();
  }

  @override
  void didUpdateWidget(_AccessDeniedNotice old) {
    super.didUpdateWidget(old);
    // The home page is reused when a denied navigation redirects to it.
    if (widget.show && !old.show) _notify();
  }

  void _notify() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(l10n.accessDeniedMessage),
        duration: const Duration(seconds: 5),
      ));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Provides an [InfoContentCubit] that fetches the public contact data for the
/// Session country in the current locale. Without a Session, or when the
/// profile has no country, it uses [_defaultInfoCountry].
/// Country used for public contact data when no Session country is known.
const String _defaultInfoCountry = 'US';

class _InfoContentScope extends StatelessWidget {
  const _InfoContentScope({required this.repository, required this.child});

  final InfoContentRepository repository;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode;
    String countryOf(OnboardingState s) {
      final c = s.profile?.country.trim().toUpperCase();
      return (c == null || c.isEmpty) ? _defaultInfoCountry : c;
    }

    return BlocProvider(
      create: (c) => InfoContentCubit(repository)
        ..fetch(
          country: c.read<AuthBloc>().state is Authenticated
              ? countryOf(c.read<OnboardingBloc>().state)
              : _defaultInfoCountry,
          lang: lang,
        ),
      child: BlocListener<OnboardingBloc, OnboardingState>(
        listenWhen: (a, b) => countryOf(a) != countryOf(b),
        listener: (context, s) => context
            .read<InfoContentCubit>()
            .fetch(country: countryOf(s), lang: lang),
        child: child,
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.notFoundMessage, key: const Key('not-found')),
          TextButton(
            onPressed: () => context.go(const AppRoute.portal().location),
            child: Text(l10n.portalBackToPortal),
          ),
        ],
      ),
    );
  }
}
