import 'dart:math';

import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/features/admin/bloc/sync_monitor_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/admin/presentation/sync_monitor_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

// Feature: admin-oracle-sync-monitor, Properties 1, 2 and 3.
// Randomized rows (seeded, reproducible) are rendered through the real
// SyncMonitorView + SyncMonitorBloc; only the repository is faked.

const _runs = 40;

class _Repo implements AdminRepository {
  _Repo(this.status, this.cases, this.errors);
  final List<SyncStatusRow> status;
  final List<SyncedCaseRow> cases;
  final List<SyncErrorRow> errors;

  @override
  Future<SyncPage<SyncStatusRow>> syncStatus() async =>
      SyncPage<SyncStatusRow>(status, null, queriedAt: DateTime.utc(2025, 1, 1));

  @override
  Future<SyncPage<SyncedCaseRow>> syncCases(
          {String? status, int limit = 25, String? nextToken}) async =>
      SyncPage<SyncedCaseRow>(cases, null, queriedAt: DateTime.utc(2025, 1, 1));

  @override
  Future<SyncPage<SyncErrorRow>> syncErrors(
          {String? state, int limit = 25, String? nextToken}) async =>
      SyncPage<SyncErrorRow>(errors, null, queriedAt: DateTime.utc(2025, 1, 1));

  @override
  Future<AdminUsersPage> listUsers(
          {String? status, int limit = 50, String? nextToken}) =>
      throw UnimplementedError();

  @override
  Future<AdminUser> setUserStatus(String userSub, String status,
          {String? reason}) =>
      throw UnimplementedError();

  @override
  Future<AdminStats> stats(DateRange range, {String? userSub}) =>
      throw UnimplementedError();
}

const _letters = 'abcdefghijklmnopqrstuvwxyz';

String _word(Random r, String prefix) =>
    '$prefix${List.generate(3 + r.nextInt(5), (_) => _letters[r.nextInt(26)]).join()}';

DateTime _date(Random r) => DateTime.utc(2020 + r.nextInt(6), 1 + r.nextInt(12),
    1 + r.nextInt(28), r.nextInt(24), r.nextInt(60));

DateTime? _dateOrNull(Random r) => r.nextBool() ? _date(r) : null;

List<SyncStatusRow> _genStatus(Random r) => [
      for (var i = 0; i < r.nextInt(7); i++)
        SyncStatusRow(
          entity: _word(r, 'ent$i-'),
          lastSyncAt: _dateOrNull(r),
          rowsApplied: r.nextInt(1000),
          rowsErrored: r.nextInt(1000),
          lastReconcileAt: _dateOrNull(r),
          lastReconcileSummary: r.nextBool() ? _word(r, 'sum$i-') : null,
          pendingErrors: r.nextBool() ? 0 : 1 + r.nextInt(500),
        ),
    ];

List<SyncedCaseRow> _genCases(Random r) => [
      for (var i = 0; i < r.nextInt(7); i++)
        SyncedCaseRow(
          caseId: _word(r, 'case$i-'),
          status: 'ACTIVO',
          personFullName: _word(r, 'name$i-'),
          createdAt: _date(r),
          lastSightingAt: _dateOrNull(r),
        ),
    ];

List<SyncErrorRow> _genErrors(Random r) => [
      for (var i = 0; i < r.nextInt(7); i++)
        SyncErrorRow(
          errorId: i + 1,
          sourceTable: _word(r, 'tbl$i-'),
          itemKey: _word(r, 'key$i-'),
          errorCode: _word(r, 'code$i-'),
          errorMessage: _word(r, 'msg$i-'),
          attempts: r.nextInt(50),
          createdAt: _date(r),
          state: syncErrorStateValues[r.nextInt(3)],
        ),
    ];

Widget _host(AdminRepository repo) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: RepositoryProvider<AdminRepository>.value(
          value: repo,
          child: const SyncMonitorScreen(),
        ),
      ),
    );

void main() {
  testWidgets(
    'Properties 1, 2, 3: rows render one per item with all columns and a '
    'non-color-only pending badge',
    (tester) async {
      tester.view.physicalSize = const Size(2400, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (var seed = 0; seed < _runs; seed++) {
        final r = Random(seed);
        final status = _genStatus(r);
        final cases = _genCases(r);
        final errors = _genErrors(r);
        final reason = 'seed=$seed';

        await tester.pumpWidget(_host(_Repo(status, cases, errors)));
        // Bounded pumps: the fake repository completes synchronously.
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
            tester
                .element(find.byType(SyncMonitorView))
                .read<SyncMonitorBloc>()
                .state
                .errors
                .status,
            SyncSectionStatus.loaded,
            reason: 'seed=$seed');

        final ctx = tester.element(find.byType(SyncMonitorView));
        final l10n = AppLocalizations.of(ctx)!;
        String t(DateTime? d) => formatSyncTime(ctx, d);

        // Property 1: one rendered row per item (zero items: no table).
        void countRows(Key tableKey, int n, List<String> idTexts) {
          if (n == 0) {
            expect(find.byKey(tableKey), findsNothing, reason: reason);
            return;
          }
          final table = tester.widget<DataTable>(find.byKey(tableKey));
          expect(table.rows.length, n, reason: reason);
          for (final id in idTexts) {
            expect(find.text(id), findsOneWidget, reason: '$reason $id');
          }
        }

        countRows(const Key('sync-status-table'), status.length,
            [for (final s in status) s.entity]);
        countRows(const Key('sync-cases-table'), cases.length,
            [for (final c in cases) c.caseId]);
        countRows(const Key('sync-errors-table'), errors.length,
            [for (final e in errors) e.itemKey]);
        expect(
          find.byWidgetPredicate((w) =>
              w.key is Key &&
              (w.key as Key).toString().contains('sync-badge-')),
          findsNWidgets(status.length),
          reason: reason,
        );

        // Property 2: every required column value is rendered.
        for (final s in status) {
          expect(find.text(s.entity), findsOneWidget, reason: reason);
          expect(find.text(t(s.lastSyncAt)), findsWidgets, reason: reason);
          expect(find.text('${s.rowsApplied}'), findsWidgets, reason: reason);
          expect(find.text('${s.rowsErrored}'), findsWidgets, reason: reason);
          expect(find.text(t(s.lastReconcileAt)), findsWidgets, reason: reason);
          if (s.lastReconcileSummary != null) {
            expect(find.text(s.lastReconcileSummary!), findsOneWidget,
                reason: reason);
          }
          expect(
            find.descendant(
                of: find.byKey(Key('sync-badge-${s.entity}')),
                matching: find.textContaining(
                    s.pendingErrors == 0 ? l10n.syncHealthy : '${s.pendingErrors}')),
            findsOneWidget,
            reason: reason,
          );
        }
        for (final e in errors) {
          expect(find.text(e.sourceTable), findsOneWidget, reason: reason);
          expect(find.text(e.itemKey), findsOneWidget, reason: reason);
          expect(find.text(e.errorCode), findsOneWidget, reason: reason);
          expect(find.text(e.errorMessage), findsOneWidget, reason: reason);
          expect(find.text('${e.attempts}'), findsWidgets, reason: reason);
          expect(find.text(t(e.createdAt)), findsWidgets, reason: reason);
          final label = switch (e.state) {
            syncStatePending => l10n.syncStatePendiente,
            syncStateReprocessed => l10n.syncStateReprocesado,
            _ => l10n.syncStateDescartado,
          };
          expect(find.text(label), findsWidgets, reason: reason);
        }
        for (final c in cases) {
          expect(find.text(c.personFullName), findsOneWidget, reason: reason);
          expect(find.text(c.status), findsWidgets, reason: reason);
        }

        // Property 3: badge has icon and text, distinct for healthy/pending.
        for (final s in status) {
          final badge = find.byKey(Key('sync-badge-${s.entity}'));
          final healthy = s.pendingErrors == 0;
          expect(
            find.descendant(
                of: badge,
                matching: find.byIcon(
                    healthy ? Icons.check_circle_outline : Icons.warning_amber)),
            findsOneWidget,
            reason: reason,
          );
          final text = tester
              .widget<Text>(find.descendant(of: badge, matching: find.byType(Text)))
              .data!;
          expect(text, healthy ? l10n.syncHealthy : l10n.syncPendingCount(s.pendingErrors),
              reason: reason);
          expect(text.isNotEmpty, isTrue);
          if (!healthy) {
            expect(text, isNot(l10n.syncHealthy), reason: reason);
            expect(
              find.descendant(
                  of: badge, matching: find.byIcon(Icons.check_circle_outline)),
              findsNothing,
              reason: reason,
            );
          }
        }

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    },
  );
}
