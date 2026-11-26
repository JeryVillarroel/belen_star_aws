import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/presentation/portal_navigation.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Public landing screen (Req 8.1). Needs a [PortalBloc] above it.
/// [hasSession] decides whether the login and register entries show.
class PortalPage extends StatefulWidget {
  const PortalPage({super.key, required this.hasSession});

  final bool hasSession;

  @override
  State<PortalPage> createState() => _PortalPageState();
}

class _PortalPageState extends State<PortalPage> {
  @override
  void initState() {
    super.initState();
    final PortalBloc bloc = context.read<PortalBloc>();
    if (bloc.state is PortalInitial) bloc.add(const PortalOpened());
  }

  void _open(PublicCase c) => context.go(AppRoute.publicCase(c.caseId).location);

  Widget _emptyView(BuildContext context, AppLocalizations l10n, String country) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Text(l10n.portalEmptyForCountry(countryDisplayName(l10n, country)),
            key: const Key('portal-empty'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }

  Widget _loadedView(BuildContext context, AppLocalizations l10n, List<PublicCase> shown, String country) {
    if (shown.isEmpty) return _emptyView(context, l10n, country);
    return PortalCarouselView(cases: shown, onSelect: _open);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return BlocBuilder<PortalBloc, PortalState>(
      builder: (BuildContext context, PortalState state) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            const _GuideLink(),
            const SizedBox(height: 8),
            _Header(hasSession: widget.hasSession),
            const SizedBox(height: 12),
            CountryFilter(
              value: state.selectedCountry,
              onChanged: (String c) => context.read<PortalBloc>().add(PortalCountrySelected(c)),
            ),
            const SizedBox(height: 12),
            switch (state) {
              PortalInitial() || PortalLoading() => const SkeletonList(count: 3, itemHeight: 140),
              PortalError(:final failure) => _ErrorBox(failure: failure),
              PortalEmpty(:final selectedCountry) => _emptyView(context, l10n, selectedCountry),
              PortalLoaded(:final cases, :final selectedCountry) =>
                _loadedView(context, l10n, filterByCountry(cases, selectedCountry), selectedCountry),
            },
          ],
        );
      },
    );
  }
}

/// Visible link to the Guide_Page near the top of the Portal (Req 2.6).
class _GuideLink extends StatelessWidget {
  const _GuideLink();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonalIcon(
        key: const Key('portal-guide-link'),
        icon: const Icon(Icons.help_outline),
        label: Text(l10n.infoPortalGuideLink),
        onPressed: () => context.go(const AppRoute.infoGuide().location),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.hasSession});

  final bool hasSession;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(l10n.portalTitle, style: Theme.of(context).textTheme.headlineSmall),
        if (!hasSession) ...<Widget>[
          FilledButton(
            key: const Key('portal-login'),
            onPressed: () => context.go(const AppRoute.login().location),
            child: Text(l10n.actionSignIn),
          ),
          OutlinedButton(
            key: const Key('portal-register'),
            onPressed: () => context.go(const AppRoute.register().location),
            child: Text(l10n.actionSignUp),
          ),
        ],
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.failure});

  final Failure failure;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(children: <Widget>[
        Text(failure.message, key: const Key('portal-error')),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => context.read<PortalBloc>().add(const PortalRefreshed()),
          child: Text(l10n.actionRetry),
        ),
      ]),
    );
  }
}

/// Public detail of a case (Req 8.7). Reads the case from the Portal list,
/// since the API has no public single-case route.
class PortalCaseDetailPage extends StatefulWidget {
  const PortalCaseDetailPage({super.key, required this.caseId, required this.hasSession});

  final String caseId;
  final bool hasSession;

  @override
  State<PortalCaseDetailPage> createState() => _PortalCaseDetailPageState();
}

class _PortalCaseDetailPageState extends State<PortalCaseDetailPage> {
  @override
  void initState() {
    super.initState();
    final PortalBloc bloc = context.read<PortalBloc>();
    if (bloc.state is PortalInitial) bloc.add(const PortalOpened());
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return BlocBuilder<PortalBloc, PortalState>(
      builder: (BuildContext context, PortalState state) {
        if (state is PortalInitial || state is PortalLoading) {
          return const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 2, itemHeight: 160));
        }
        PublicCase? item;
        if (state is PortalLoaded) {
          for (final PublicCase c in filterByCountry(state.cases, state.selectedCountry)) {
            if (c.caseId == widget.caseId) item = c;
          }
        }
        if (item == null) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(l10n.portalCaseNotAvailable, key: const Key('portal-detail-missing')),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => context.go(const AppRoute.portal().location),
                child: Text(l10n.portalBackToPortal),
              ),
            ]),
          );
        }
        final PublicCase c = item;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Text(l10n.portalDetailTitle, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            CasePhoto(photoUrl: c.photoUrl, height: 280),
            const SizedBox(height: 12),
            CaseFacts(item: c, showDistance: false),
            if ((c.gender ?? '').isNotEmpty) Text(l10n.portalGender(c.gender!)),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 8, children: <Widget>[
              FilledButton.icon(
                key: const Key('portal-report-sighting'),
                icon: const Icon(Icons.visibility),
                label: Text(l10n.portalReportSighting),
                onPressed: () => context.go(
                    reportSightingLocation(hasSession: widget.hasSession, caseId: c.caseId)),
              ),
              TextButton(
                onPressed: () => context.go(const AppRoute.portal().location),
                child: Text(l10n.portalBackToPortal),
              ),
            ]),
          ],
        );
      },
    );
  }
}
