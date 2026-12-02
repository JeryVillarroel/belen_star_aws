import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/util/query_builders.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/features/cases/bloc/case_list_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Case list with status and page-size filters (Req 9.1 to 9.3).
/// Creates its own [CaseListBloc] from the [CasesRepository] in context.
class CaseListScreen extends StatelessWidget {
  const CaseListScreen({super.key, required this.onOpenCase});

  /// Called with the case id when the user selects a case.
  final void Function(String caseId) onOpenCase;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) =>
        CaseListBloc(c.read<CasesRepository>())..add(const CaseListOpened()),
    child: CaseListView(onOpenCase: onOpenCase),
  );
}

/// View over an ambient [CaseListBloc].
class CaseListView extends StatelessWidget {
  const CaseListView({super.key, required this.onOpenCase});

  final void Function(String caseId) onOpenCase;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<CaseListBloc, CaseListState>(
      builder: (context, state) {
        final bloc = context.read<CaseListBloc>();
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: Breakpoint.maxContentWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...[
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppTokens.space16,
                      AppTokens.space16,
                      AppTokens.space16,
                      0,
                    ),
                    child: PageHeader(title: l10n.casesListTitle),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppTokens.space16,
                      0,
                      AppTokens.space16,
                      AppTokens.space16,
                    ),
                    child: Wrap(
                      spacing: AppTokens.space12,
                      runSpacing: AppTokens.space12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String?>(
                            key: const Key('cases-status-filter'),
                            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
                            initialValue: state.statusFilter,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.casesStatusFilter,
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(l10n.casesStatusAll),
                              ),
                              for (final s in caseStatusValues)
                                DropdownMenuItem<String?>(
                                  value: s,
                                  child: Text(caseStatusLabel(l10n, s)),
                                ),
                            ],
                            onChanged: (v) =>
                                bloc.add(CaseListFilterChanged(v)),
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: DropdownButtonFormField<int>(
                            key: const Key('cases-limit'),
                            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
                            initialValue: state.limit,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.casesLimit,
                            ),
                            items: [
                              for (final n in _limitOptions(state.limit))
                                DropdownMenuItem(value: n, child: Text('$n')),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                bloc.add(CaseListLimitChanged(v));
                              }
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.actionRefresh,
                          onPressed: () => bloc.add(const CaseListRefreshed()),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                  ),
                ],
                Expanded(child: _body(context, l10n, state, bloc)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Offered page sizes within 1 to 100; always contains the current value.
  static List<int> _limitOptions(int current) {
    final s = <int>{1, 10, 20, 50, 100, current}.toList()..sort();
    return s;
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    CaseListState state,
    CaseListBloc bloc,
  ) {
    switch (state.status) {
      case CaseListStatus.loading:
        return const SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: AppTokens.space16,
          ),
          child: AppSkeletonList(count: 4, itemHeight: 72),
        );
      case CaseListStatus.failure:
        return _Scrollable(
          child: ErrorStateView(
            message: l10n.casesLoadError,
            onRetry: () => bloc.add(const CaseListRefreshed()),
          ),
        );
      case CaseListStatus.loaded:
        if (state.cases.isEmpty) {
          return _Scrollable(child: EmptyStateView(title: l10n.casesEmpty));
        }
        final columns = Breakpoint.of(MediaQuery.sizeOf(context).width).columns;
        final rows = (state.cases.length / columns).ceil();
        // Rows are built lazily, so long lists stay cheap; each row holds
        // `columns` tiles of equal width and equal height.
        return RefreshIndicator(
          onRefresh: () async => bloc.add(const CaseListRefreshed()),
          child: ListView.builder(
            padding: AppTokens.padding16,
            itemCount: rows,
            itemBuilder: (context, r) => Padding(
              padding: const EdgeInsetsDirectional.only(
                bottom: AppTokens.space12,
              ),
              child: StaggeredItem(
                index: r,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) const SizedBox(width: AppTokens.space12),
                        Expanded(
                          child: r * columns + c < state.cases.length
                              ? _CaseTile(
                                  record: state.cases[r * columns + c],
                                  onOpen: onOpenCase,
                                  l10n: l10n,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }
}

/// Centers [child] and scrolls it when the area is too short (large text).
class _Scrollable extends StatelessWidget {
  const _Scrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

class _CaseTile extends StatelessWidget {
  const _CaseTile({
    required this.record,
    required this.onOpen,
    required this.l10n,
  });

  final CaseRecord record;
  final void Function(String caseId) onOpen;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final status = CaseStatus.tryParse(record.status);
    return BorderedCard(
      key: Key('case-tile-${record.caseId}'),
      onTap: () => onOpen(record.caseId),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(record.data.fullName, style: tokens.subtitle),
                const SizedBox(height: AppTokens.space8),
                Wrap(
                  spacing: AppTokens.space12,
                  runSpacing: AppTokens.space4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (status != null)
                      StatusBadge(status: status)
                    else
                      Text(
                        caseStatusLabel(l10n, record.status),
                        style: tokens.body,
                      ),
                    Text('${record.data.age}', style: tokens.body),
                    LocalTimeText(
                      record.data.lastSeenAt,
                      style: tokens.caption,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTokens.space8),
          Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
