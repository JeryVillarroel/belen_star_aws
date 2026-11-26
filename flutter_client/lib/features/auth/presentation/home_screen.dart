import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/case_form/presentation/case_form_screen.dart';
import 'package:belen_star/features/home/bloc/home_bloc.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/home/presentation/home_carousel.dart';
import 'package:belen_star/features/home/presentation/home_scope_switch.dart';
import 'package:belen_star/features/home/presentation/home_skeleton.dart';
import 'package:belen_star/features/home/presentation/home_states.dart';
import 'package:belen_star/features/home/presentation/home_status_chips.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Localized description of what [group] can do on its home screen.
String homeTextFor(AppLocalizations l10n, ProfileGroup group) =>
    switch (group) {
      ProfileGroup.administrador => l10n.authHomeAdmin,
      ProfileGroup.policia => l10n.authHomePolice,
      ProfileGroup.denunciante => l10n.authHomeComplainant,
      ProfileGroup.reportador => l10n.authHomeReporter,
    };

/// Home with a profile-aware carousel of cases. Needs a [HomeBloc] above it.
/// A user in several groups sees one description block per group. Sign out
/// goes to the Portal.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.viewer});

  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final groups = ProfileGroup.values.where(viewer.groups.contains).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.authHomeTitle),
        actions: [
          TextButton.icon(
            key: const Key('sign-out'),
            icon: const Icon(Icons.logout),
            label: Text(l10n.actionSignOut),
            onPressed: () {
              context.read<AuthBloc>().add(const SignedOut());
              context.go('/');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (groups.isEmpty) Text(l10n.authHomeNoGroup),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(homeTextFor(l10n, g)),
            ),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: HomeGuideLink(),
          ),
          BlocBuilder<HomeBloc, HomeState>(
            builder: (context, state) => _HomeBody(state: state, viewer: viewer),
          ),
        ],
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.state, required this.viewer});

  final HomeState state;
  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    final mode = state.mode;
    if (mode == HomeMode.none) return const SizedBox.shrink();
    final bloc = context.read<HomeBloc>();
    final Widget content = switch (state.status) {
      HomeStatus.loading => const HomeSkeleton(),
      HomeStatus.failure =>
        HomeErrorView(onRetry: () => bloc.add(const HomeRetried())),
      HomeStatus.loaded => state.items.isEmpty
          ? HomeEmptyView(mode: mode, scope: state.scope)
          : HomeCarousel(items: state.items, mode: mode),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        HomeScopeSwitch(
          scope: state.scope,
          onChanged: (s) => bloc.add(HomeScopeChanged(s)),
        ),
        const SizedBox(height: 12),
        if (mode == HomeMode.complainant) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CreateCaseButton(viewer: viewer),
          ),
          const SizedBox(height: 12),
        ],
        if (mode == HomeMode.staff && state.scope == HomeScope.defaultView) ...[
          HomeStatusChips(
            selected: state.selected,
            onToggle: (s) => bloc.add(HomeStatusToggled(s)),
          ),
          const SizedBox(height: 12),
        ],
        content,
      ],
    );
  }
}
