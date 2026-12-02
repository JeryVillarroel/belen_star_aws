import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/models/case_models.dart' show CaseStatus;
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/features/admin/bloc/sync_monitor_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Localized message of a sync monitor failure. Each of the four Oracle
/// error codes has its own message (Req 7.5).
String syncFailureMessage(AppLocalizations l10n, Failure f) => switch (f) {
  SyncDisabledFailure() => l10n.syncErrSyncDisabled,
  OracleUnavailableFailure() => l10n.syncErrOracleUnavailable,
  OracleQueryFailedFailure() => l10n.syncErrOracleQueryFailed,
  OracleTimeoutFailure() => l10n.syncErrOracleTimeout,
  _ => l10n.syncErrGeneric,
};

String _stateLabel(AppLocalizations l10n, String state) => switch (state) {
  syncStatePending => l10n.syncStatePendiente,
  syncStateReprocessed => l10n.syncStateReprocesado,
  syncStateDiscarded => l10n.syncStateDescartado,
  _ => state,
};

/// Date and time in the device time zone using the active locale (Req 2.3).
String formatSyncTime(BuildContext context, DateTime? t) {
  if (t == null) return AppLocalizations.of(context)!.syncNever;
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.yMd(locale).add_Hm().format(t.toLocal());
}

/// Oracle sync monitor. Creates its own [SyncMonitorBloc] from the
/// [AdminRepository] in context.
class SyncMonitorScreen extends StatelessWidget {
  const SyncMonitorScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (c) => SyncMonitorBloc(c.read<AdminRepository>())
      ..add(const SyncStatusLoaded())
      ..add(const SyncCasesLoaded())
      ..add(const SyncErrorsLoaded()),
    child: const SyncMonitorView(),
  );
}

/// View over an ambient [SyncMonitorBloc]: three independent tables.
class SyncMonitorView extends StatelessWidget {
  const SyncMonitorView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<SyncMonitorBloc, SyncMonitorState>(
      listenWhen: (p, c) =>
          (c.cases.actionSeq != p.cases.actionSeq &&
              c.cases.actionFailure != null) ||
          (c.errors.actionSeq != p.errors.actionSeq &&
              c.errors.actionFailure != null),
      listener: (context, state) {
        final f = state.errors.actionFailure ?? state.cases.actionFailure;
        if (f == null) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(syncFailureMessage(l10n, f))));
      },
      builder: (context, state) {
        final bloc = context.read<SyncMonitorBloc>();
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: ListView(
              padding: AppTokens.padding16,
              children: [
                PageHeader(title: l10n.syncTitle, maxWidth: double.infinity),
                _statusSection(context, l10n, state.status, bloc),
                const SizedBox(height: AppTokens.space24),
                _casesSection(context, l10n, state.cases, bloc),
                const SizedBox(height: AppTokens.space24),
                _errorsSection(context, l10n, state.errors, bloc),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(
    BuildContext context,
    AppLocalizations l10n, {
    required String title,
    required DateTime? queriedAt,
    required VoidCallback onRefresh,
    required Key refreshKey,
  }) => SectionHeader(
    title: title,
    subtitle: queriedAt == null
        ? null
        : l10n.syncQueriedAt(formatSyncTime(context, queriedAt)),
    action: IconButton(
      key: refreshKey,
      tooltip: l10n.syncRefresh,
      onPressed: onRefresh,
      icon: const Icon(Icons.refresh),
    ),
  );

  /// Shared loading / failure / empty / table body of one section.
  Widget _body<T>(
    AppLocalizations l10n,
    SyncSection<T> s, {
    required String emptyText,
    required VoidCallback onRetry,
    required Widget Function(List<T> rows) table,
    VoidCallback? onLoadMore,
    Key? loadMoreKey,
  }) {
    switch (s.status) {
      case SyncSectionStatus.loading:
        return const SizedBox(
          height: 160,
          child: SingleChildScrollView(
            physics: NeverScrollableScrollPhysics(),
            child: AppSkeletonList(),
          ),
        );
      case SyncSectionStatus.failure:
        return ErrorStateView(
          message: s.failure == null
              ? l10n.syncErrGeneric
              : syncFailureMessage(l10n, s.failure!),
          onRetry: onRetry,
        );
      case SyncSectionStatus.loaded:
        final rows = s.rows.items;
        if (rows.isEmpty) return EmptyStateView(title: emptyText);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BorderedCard(
              padding: EdgeInsets.zero,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: table(rows),
              ),
            ),
            if (s.rows.nextToken != null && onLoadMore != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  top: AppTokens.space8,
                ),
                child: Center(
                  child: s.loadingMore
                      ? const CircularProgressIndicator()
                      : OutlinedButton(
                          key: loadMoreKey,
                          onPressed: onLoadMore,
                          child: Text(l10n.syncLoadMore),
                        ),
                ),
              ),
          ],
        );
    }
  }

  Widget _statusSection(
    BuildContext context,
    AppLocalizations l10n,
    SyncSection<SyncStatusRow> s,
    SyncMonitorBloc bloc,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(
        context,
        l10n,
        title: l10n.syncSectionStatus,
        queriedAt: s.queriedAt,
        onRefresh: () => bloc.add(const SyncStatusLoaded()),
        refreshKey: const Key('sync-refresh-status'),
      ),
      _body<SyncStatusRow>(
        l10n,
        s,
        emptyText: l10n.syncEmptyStatus,
        onRetry: () => bloc.add(const SyncStatusLoaded()),
        table: (rows) => DataTable(
          key: const Key('sync-status-table'),
          columns: [
            DataColumn(label: Text(l10n.syncColEntity)),
            DataColumn(label: Text(l10n.syncColLastSync)),
            DataColumn(label: Text(l10n.syncColRowsApplied), numeric: true),
            DataColumn(label: Text(l10n.syncColRowsErrored), numeric: true),
            DataColumn(label: Text(l10n.syncColPendingErrors)),
            DataColumn(label: Text(l10n.syncColLastReconcile)),
            DataColumn(label: Text(l10n.syncColReconcileSummary)),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                key: ValueKey('sync-status-${r.entity}'),
                cells: [
                  DataCell(Text(r.entity)),
                  DataCell(Text(formatSyncTime(context, r.lastSyncAt))),
                  DataCell(Text('${r.rowsApplied}')),
                  DataCell(Text('${r.rowsErrored}')),
                  DataCell(_PendingBadge(row: r, l10n: l10n)),
                  DataCell(Text(formatSyncTime(context, r.lastReconcileAt))),
                  DataCell(Text(r.lastReconcileSummary ?? '')),
                ],
              ),
          ],
        ),
      ),
    ],
  );

  Widget _casesSection(
    BuildContext context,
    AppLocalizations l10n,
    SyncSection<SyncedCaseRow> s,
    SyncMonitorBloc bloc,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(
        context,
        l10n,
        title: l10n.syncSectionCases,
        queriedAt: s.queriedAt,
        onRefresh: () => bloc.add(const SyncCasesLoaded()),
        refreshKey: const Key('sync-refresh-cases'),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: 220,
          child: DropdownButtonFormField<String?>(
            key: const Key('sync-cases-filter'),
            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
            initialValue: s.filter,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.syncFilterStatus),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.syncFilterAll),
              ),
              for (final c in CaseStatus.values)
                DropdownMenuItem<String?>(value: c.wire, child: Text(c.wire)),
            ],
            onChanged: (v) => bloc.add(SyncCasesFilterChanged(v)),
          ),
        ),
      ),
      const SizedBox(height: AppTokens.space8),
      _body<SyncedCaseRow>(
        l10n,
        s,
        emptyText: l10n.syncEmptyCases,
        onRetry: () => bloc.add(const SyncCasesLoaded()),
        onLoadMore: () => bloc.add(const SyncCasesLoadMore()),
        loadMoreKey: const Key('sync-cases-load-more'),
        table: (rows) => DataTable(
          key: const Key('sync-cases-table'),
          columns: [
            DataColumn(label: Text(l10n.syncColCaseId)),
            DataColumn(label: Text(l10n.syncColCaseName)),
            DataColumn(label: Text(l10n.syncColCaseStatus)),
            DataColumn(label: Text(l10n.syncColCaseUpdatedAt)),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                key: ValueKey('sync-case-${r.caseId}'),
                cells: [
                  DataCell(Text(r.caseId)),
                  DataCell(Text(r.personFullName)),
                  DataCell(Text(r.status)),
                  DataCell(
                    Text(formatSyncTime(context, r.lastSightingAt ?? r.createdAt)),
                  ),
                ],
              ),
          ],
        ),
      ),
    ],
  );

  Widget _errorsSection(
    BuildContext context,
    AppLocalizations l10n,
    SyncSection<SyncErrorRow> s,
    SyncMonitorBloc bloc,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(
        context,
        l10n,
        title: l10n.syncSectionErrors,
        queriedAt: s.queriedAt,
        onRefresh: () => bloc.add(const SyncErrorsLoaded()),
        refreshKey: const Key('sync-refresh-errors'),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: 220,
          child: DropdownButtonFormField<String?>(
            key: const Key('sync-errors-filter'),
            iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
            initialValue: s.filter,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.syncFilterState),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.syncFilterAll),
              ),
              for (final v in syncErrorStateValues)
                DropdownMenuItem<String?>(
                  value: v,
                  child: Text(_stateLabel(l10n, v)),
                ),
            ],
            onChanged: (v) => bloc.add(SyncErrorsFilterChanged(v)),
          ),
        ),
      ),
      const SizedBox(height: AppTokens.space8),
      _body<SyncErrorRow>(
        l10n,
        s,
        emptyText: l10n.syncEmptyErrors,
        onRetry: () => bloc.add(const SyncErrorsLoaded()),
        onLoadMore: () => bloc.add(const SyncErrorsLoadMore()),
        loadMoreKey: const Key('sync-errors-load-more'),
        table: (rows) => DataTable(
          key: const Key('sync-errors-table'),
          dataRowMaxHeight: 72,
          columns: [
            DataColumn(label: Text(l10n.syncColSourceTable)),
            DataColumn(label: Text(l10n.syncColItemKey)),
            DataColumn(label: Text(l10n.syncColErrorCode)),
            DataColumn(label: Text(l10n.syncColErrorMessage)),
            DataColumn(label: Text(l10n.syncColAttempts), numeric: true),
            DataColumn(label: Text(l10n.syncColCreatedAt)),
            DataColumn(label: Text(l10n.syncColState)),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                key: ValueKey('sync-error-${r.errorId}'),
                cells: [
                  DataCell(Text(r.sourceTable)),
                  DataCell(Text(r.itemKey)),
                  DataCell(Text(r.errorCode)),
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Text(
                        r.errorMessage,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  DataCell(Text('${r.attempts}')),
                  DataCell(Text(formatSyncTime(context, r.createdAt))),
                  DataCell(Text(_stateLabel(l10n, r.state))),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

/// Pending-errors badge: icon plus text, never color alone (Req 2.4, 2.5).
class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.row, required this.l10n});

  final SyncStatusRow row;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final healthy = row.pendingErrors == 0;
    final style = tokens.status.of(
      healthy ? CaseStatus.activo : CaseStatus.enInvestigacion,
    );
    return DecoratedBox(
      key: Key('sync-badge-${row.entity}'),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: AppTokens.radius8,
        border: Border.all(color: style.border),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppTokens.space8,
          vertical: AppTokens.space4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              healthy ? Icons.check_circle_outline : Icons.warning_amber,
              size: 16,
              color: style.foreground,
            ),
            const SizedBox(width: AppTokens.space4),
            Text(
              healthy
                  ? l10n.syncHealthy
                  : l10n.syncPendingCount(row.pendingErrors),
              style: tokens.label.copyWith(color: style.foreground),
            ),
          ],
        ),
      ),
    );
  }
}
