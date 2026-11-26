import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/util/query_builders.dart';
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
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l10n.casesListTitle,
                          style: Theme.of(context).textTheme.headlineSmall),
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String?>(
                          key: const Key('cases-status-filter'),
                          initialValue: state.statusFilter,
                          isExpanded: true,
                          decoration:
                              InputDecoration(labelText: l10n.casesStatusFilter),
                          items: [
                            DropdownMenuItem<String?>(
                                value: null, child: Text(l10n.casesStatusAll)),
                            for (final s in caseStatusValues)
                              DropdownMenuItem<String?>(
                                  value: s,
                                  child: Text(caseStatusLabel(l10n, s))),
                          ],
                          onChanged: (v) => bloc.add(CaseListFilterChanged(v)),
                        ),
                      ),
                      SizedBox(
                        width: 160,
                        child: DropdownButtonFormField<int>(
                          key: const Key('cases-limit'),
                          initialValue: state.limit,
                          isExpanded: true,
                          decoration:
                              InputDecoration(labelText: l10n.casesLimit),
                          items: [
                            for (final n in _limitOptions(state.limit))
                              DropdownMenuItem(value: n, child: Text('$n')),
                          ],
                          onChanged: (v) {
                            if (v != null) bloc.add(CaseListLimitChanged(v));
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

  Widget _body(BuildContext context, AppLocalizations l10n, CaseListState state,
      CaseListBloc bloc) {
    switch (state.status) {
      case CaseListStatus.loading:
        return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: LoadingSkeleton());
      case CaseListStatus.failure:
        return ErrorRetry(
            message: l10n.casesLoadError,
            onRetry: () => bloc.add(const CaseListRefreshed()));
      case CaseListStatus.loaded:
        if (state.cases.isEmpty) {
          return Center(child: Text(l10n.casesEmpty));
        }
        return RefreshIndicator(
          onRefresh: () async => bloc.add(const CaseListRefreshed()),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: state.cases.length,
            itemBuilder: (context, i) => StaggeredItem(
              index: i,
              child: _CaseTile(
                  record: state.cases[i], onOpen: onOpenCase, l10n: l10n),
            ),
          ),
        );
    }
  }
}

class _CaseTile extends StatelessWidget {
  const _CaseTile(
      {required this.record, required this.onOpen, required this.l10n});

  final CaseRecord record;
  final void Function(String caseId) onOpen;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        key: Key('case-tile-${record.caseId}'),
        title: Text(record.data.fullName),
        subtitle: Wrap(
          spacing: 12,
          children: [
            Text(caseStatusLabel(l10n, record.status)),
            Text('${record.data.age}'),
            LocalTimeText(record.data.lastSeenAt),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => onOpen(record.caseId),
      ),
    );
  }
}
