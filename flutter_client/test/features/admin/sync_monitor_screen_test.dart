import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/admin/presentation/sync_monitor_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Repository whose three sync endpoints are controlled by the test.
class FakeSyncRepo implements AdminRepository {
  Completer<SyncPage<SyncStatusRow>>? statusGate;
  Failure? statusFailure;
  Failure? casesFailure;
  Failure? errorsFailure;
  bool empty = false;
  int statusCalls = 0;
  int casesCalls = 0;
  int errorsCalls = 0;

  @override
  Future<SyncPage<SyncStatusRow>> syncStatus() async {
    statusCalls++;
    if (statusGate != null) return statusGate!.future;
    if (statusFailure != null) throw statusFailure!;
    return SyncPage<SyncStatusRow>(
      empty
          ? const []
          : const [
              SyncStatusRow(entity: 'cases', rowsApplied: 5, pendingErrors: 0),
              SyncStatusRow(entity: 'sightings', pendingErrors: 3),
            ],
      null,
      queriedAt: DateTime.utc(2025, 3, 1, 10),
    );
  }

  @override
  Future<SyncPage<SyncedCaseRow>> syncCases(
      {String? status, int limit = 25, String? nextToken}) async {
    casesCalls++;
    if (casesFailure != null) throw casesFailure!;
    return SyncPage<SyncedCaseRow>(
      empty
          ? const []
          : [
              SyncedCaseRow(
                  caseId: 'case-1',
                  status: 'ACTIVO',
                  personFullName: 'Ana Perez',
                  createdAt: DateTime.utc(2025, 1, 1)),
            ],
      null,
      queriedAt: DateTime.utc(2025, 3, 1, 10),
    );
  }

  @override
  Future<SyncPage<SyncErrorRow>> syncErrors(
      {String? state, int limit = 25, String? nextToken}) async {
    errorsCalls++;
    if (errorsFailure != null) throw errorsFailure!;
    return SyncPage<SyncErrorRow>(
      empty
          ? const []
          : [
              SyncErrorRow(
                  errorId: 9,
                  sourceTable: 'CASES',
                  itemKey: 'k1',
                  errorCode: 'E1',
                  errorMessage: 'boom',
                  attempts: 2,
                  createdAt: DateTime.utc(2025, 2, 1),
                  state: 'PENDIENTE'),
            ],
      null,
      queriedAt: DateTime.utc(2025, 3, 1, 10),
    );
  }

  // User endpoints are not used by the sync monitor.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget host(AdminRepository repo) => MaterialApp(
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

Future<void> pumpScreen(WidgetTester tester, FakeSyncRepo repo,
    {bool settle = true}) async {
  tester.view.physicalSize = const Size(1400, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(host(repo));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  testWidgets('loading: skeletons shown while the status request is pending',
      (tester) async {
    final repo = FakeSyncRepo()..statusGate = Completer();
    await pumpScreen(tester, repo, settle: false);
    expect(find.byKey(const Key('sync-status-table')), findsNothing);
    expect(find.text('Oracle sync'), findsOneWidget);
    // Finish so no pending work remains.
    repo.statusGate!.complete(const SyncPage<SyncStatusRow>([], null));
    await tester.pumpAndSettle();
  });

  testWidgets('populated: the three tables render their rows', (tester) async {
    final repo = FakeSyncRepo();
    await pumpScreen(tester, repo);
    expect(find.byKey(const Key('sync-status-table')), findsOneWidget);
    expect(find.text('cases'), findsOneWidget);
    expect(find.text('sightings'), findsOneWidget);
    expect(find.byKey(const Key('sync-badge-sightings')), findsOneWidget);
    expect(find.byKey(const Key('sync-cases-table')), findsOneWidget);
    expect(find.text('Ana Perez'), findsOneWidget);
    expect(find.byKey(const Key('sync-errors-table')), findsOneWidget);
    expect(find.text('boom'), findsOneWidget);
  });

  testWidgets('empty: each section shows its empty message', (tester) async {
    final repo = FakeSyncRepo()..empty = true;
    await pumpScreen(tester, repo);
    expect(find.text('No synchronization has run yet.'), findsOneWidget);
    expect(find.text('There are no replicated cases to show.'), findsOneWidget);
    expect(find.text('There are no sync errors to show.'), findsOneWidget);
    expect(find.byKey(const Key('sync-status-table')), findsNothing);
  });

  const messages = <String, Failure>{
    'Oracle synchronization is disabled in this environment.':
        SyncDisabledFailure(message: 'x'),
    'Oracle database is not reachable right now. Try again later.':
        OracleUnavailableFailure(message: 'x'),
    'The Oracle query failed. Try again or check the replica.':
        OracleQueryFailedFailure(message: 'x'),
    'The Oracle query took longer than 20 seconds and was cancelled.':
        OracleTimeoutFailure(message: 'x'),
  };

  for (final entry in messages.entries) {
    testWidgets('error ${entry.value.code}: distinct message, retry reloads',
        (tester) async {
      final repo = FakeSyncRepo()..statusFailure = entry.value;
      await pumpScreen(tester, repo);
      expect(find.text(entry.key), findsOneWidget);
      // Other sections are unaffected.
      expect(find.byKey(const Key('sync-cases-table')), findsOneWidget);
      expect(find.byKey(const Key('sync-status-table')), findsNothing);

      repo.statusFailure = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(repo.statusCalls, 2);
      expect(find.text(entry.key), findsNothing);
      expect(find.byKey(const Key('sync-status-table')), findsOneWidget);
    });
  }

  testWidgets('error in cases and errors sections: retry reloads each',
      (tester) async {
    final repo = FakeSyncRepo()
      ..casesFailure = const OracleTimeoutFailure(message: 'x')
      ..errorsFailure = const OracleQueryFailedFailure(message: 'x');
    await pumpScreen(tester, repo);
    expect(find.text('Retry'), findsNWidgets(2));
    expect(find.byKey(const Key('sync-status-table')), findsOneWidget);

    repo.casesFailure = null;
    repo.errorsFailure = null;
    await tester.tap(find.text('Retry').first);
    await tester.pumpAndSettle();
    expect(repo.casesCalls, 2);
    expect(repo.errorsCalls, 1);
    expect(find.byKey(const Key('sync-cases-table')), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.errorsCalls, 2);
    expect(find.byKey(const Key('sync-errors-table')), findsOneWidget);
  });

  test('navigation: only Administrator sees the sync entry', () {
    expect(navEntriesFor({ProfileGroup.administrador}),
        contains(NavEntry.adminSync));
    for (final g in ProfileGroup.values.where(
        (g) => g != ProfileGroup.administrador)) {
      expect(navEntriesFor({g}), isNot(contains(NavEntry.adminSync)),
          reason: '$g must not see the sync monitor');
    }
    expect(
        navEntriesFor({ProfileGroup.policia, ProfileGroup.administrador}),
        contains(NavEntry.adminSync));
  });
}
