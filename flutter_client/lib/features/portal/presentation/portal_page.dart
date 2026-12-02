import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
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
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space24),
      child: EmptyStateView(
        key: const Key('portal-empty'),
        icon: Icons.person_search_outlined,
        title: l10n.portalEmptyForCountry(countryDisplayName(l10n, country)),
        action: TextButton.icon(
          icon: const Icon(Icons.help_outline),
          label: Text(l10n.infoPortalGuideLink),
          onPressed: () => context.go(const AppRoute.infoGuide().location),
        ),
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
    return EnsureAppTokens(child: BlocBuilder<PortalBloc, PortalState>(
      builder: (BuildContext context, PortalState state) {
        return ListView(
          padding: AppTokens.padding16,
          children: <Widget>[
            _GuideLink(hasSession: widget.hasSession),
            const SizedBox(height: 8),
            const _Header(),
            const SizedBox(height: 12),
            CountryFilter(
              value: state.selectedCountry,
              onChanged: (String c) => context.read<PortalBloc>().add(PortalCountrySelected(c)),
            ),
            const SizedBox(height: 12),
            switch (state) {
              PortalInitial() || PortalLoading() => const AppSkeletonList(count: 3, itemHeight: 140),
              PortalError(:final failure) => _ErrorBox(failure: failure),
              PortalEmpty(:final selectedCountry) => _emptyView(context, l10n, selectedCountry),
              PortalLoaded(:final cases, :final selectedCountry) =>
                _loadedView(context, l10n, filterByCountry(cases, selectedCountry), selectedCountry),
            },
          ],
        );
      },
    ));
  }
}

/// Visible link to the Guide_Page near the top of the Portal (Req 2.6).
class _GuideLink extends StatelessWidget {
  const _GuideLink({required this.hasSession});

  final bool hasSession;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final Widget guide = FilledButton.tonalIcon(
      key: const Key('portal-guide-link'),
      icon: const Icon(Icons.help_outline),
      label: Text(l10n.infoPortalGuideLink),
      onPressed: () => context.go(const AppRoute.infoGuide().location),
    );
    if (hasSession) {
      return Align(alignment: AlignmentDirectional.centerStart, child: guide);
    }
    // Guide at the start, session buttons at the end of the same row
    // (Req 20.27-20.32); they wrap to an end-aligned second line if needed.
    return _GuideSessionRow(
      guide: guide,
      session: Wrap(
        alignment: WrapAlignment.end,
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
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
      ),
    );
  }
}

/// Lays out [guide] at the start and [session] at the end of one row. When
/// both do not fit, [session] moves to a second line, still end-aligned.
class _GuideSessionRow extends MultiChildRenderObjectWidget {
  _GuideSessionRow({required Widget guide, required Widget session})
      : super(children: <Widget>[guide, session]);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGuideSessionRow(Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderGuideSessionRow renderObject) {
    renderObject.textDirection = Directionality.of(context);
  }
}

class _GuideSessionParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderGuideSessionRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GuideSessionParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GuideSessionParentData> {
  _RenderGuideSessionRow(this._textDirection);

  static const double _gap = 12;
  static const double _lineGap = 8;

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GuideSessionParentData) child.parentData = _GuideSessionParentData();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final RenderBox guide = firstChild!;
    final RenderBox session = childAfter(guide)!;
    final double maxW = constraints.maxWidth;
    final Size g = guide.getDryLayout(BoxConstraints(maxWidth: maxW));
    Size s = session.getDryLayout(const BoxConstraints());
    final bool sameRow = g.width + _gap + s.width <= maxW;
    if (!sameRow) s = session.getDryLayout(BoxConstraints(maxWidth: maxW));
    final double height = sameRow
        ? (g.height > s.height ? g.height : s.height)
        : g.height + _lineGap + s.height;
    return constraints.constrain(Size(maxW, height));
  }

  @override
  void performLayout() {
    final RenderBox guide = firstChild!;
    final RenderBox session = childAfter(guide)!;
    final double maxW = constraints.maxWidth;
    guide.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
    // Natural (single-line) width of the session buttons.
    session.layout(const BoxConstraints(), parentUsesSize: true);
    final bool sameRow = guide.size.width + _gap + session.size.width <= maxW;
    if (!sameRow) {
      session.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
    }
    final double height = sameRow
        ? (guide.size.height > session.size.height ? guide.size.height : session.size.height)
        : guide.size.height + _lineGap + session.size.height;
    final double guideY = sameRow ? (height - guide.size.height) / 2 : 0;
    final double sessionY = sameRow ? (height - session.size.height) / 2 : guide.size.height + _lineGap;
    final bool rtl = _textDirection == TextDirection.rtl;
    double dx(RenderBox c) => rtl ? maxW - c.size.width : 0;
    (guide.parentData! as _GuideSessionParentData).offset = Offset(dx(guide), guideY);
    (session.parentData! as _GuideSessionParentData).offset =
        Offset(rtl ? 0 : maxW - session.size.width, sessionY);
    size = constraints.constrain(Size(maxW, height));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToFirstActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Text(l10n.portalTitle, style: Theme.of(context).textTheme.headlineSmall);
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.failure});

  final Failure failure;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space24),
      child: ErrorStateView.failure(
        key: const Key('portal-error'),
        failure: failure,
        onRetry: () => context.read<PortalBloc>().add(const PortalRefreshed()),
      ),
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
          return const EnsureAppTokens(
            child: Padding(
              padding: AppTokens.padding16,
              child: AppSkeletonList(count: 2, itemHeight: 160),
            ),
          );
        }
        PublicCase? item;
        if (state is PortalLoaded) {
          for (final PublicCase c in filterByCountry(state.cases, state.selectedCountry)) {
            if (c.caseId == widget.caseId) item = c;
          }
        }
        if (item == null) {
          return EnsureAppTokens(
            child: EmptyStateView(
              key: const Key('portal-detail-missing'),
              icon: Icons.search_off_outlined,
              title: l10n.portalCaseNotAvailable,
              action: TextButton(
                onPressed: () => context.go(const AppRoute.portal().location),
                child: Text(l10n.portalBackToPortal),
              ),
            ),
          );
        }
        final PublicCase c = item;
        final ThemeData theme = Theme.of(context);
        return EnsureAppTokens(
          child: ListView(
            padding: AppTokens.padding16,
            children: <Widget>[
              Align(
                alignment: AlignmentDirectional.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SectionHeader(title: l10n.portalDetailTitle),
                      const SizedBox(height: AppTokens.space12),
                      BorderedCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            LayoutBuilder(
                              builder: (BuildContext context, BoxConstraints constraints) => CasePhotoBox(
                                photoUrl: c.photoUrl,
                                width: constraints.maxWidth,
                                maxHeight: kPortalDetailPhotoMaxHeight,
                                initial: c.fullName.trim().isEmpty ? null : c.fullName.trim(),
                              ),
                            ),
                            const SizedBox(height: AppTokens.space16),
                            CaseFacts(item: c, showDistance: false),
                            if ((c.gender ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: AppTokens.space4),
                                child: Text(
                                  l10n.portalGender(c.gender!),
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.space16),
                      Wrap(spacing: AppTokens.space12, runSpacing: AppTokens.space8, children: <Widget>[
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
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
