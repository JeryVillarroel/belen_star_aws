import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/features/admin/bloc/admin_stats_bloc.dart';
import 'package:belen_star/features/admin/bloc/admin_users_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/admin/presentation/admin_stats_screen.dart';
import 'package:belen_star/features/admin/presentation/admin_users_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';

AdminUser user(String sub, {String status = 'ENABLED'}) => AdminUser(
      userSub: sub,
      fullName: 'Name $sub',
      email: '$sub@x.com',
      phone: '+50212345678',
      country: 'GT',
      profile: 'Denunciante',
      status: status,
      whatsappVerified: true,
    );

class FakeAdminRepo implements AdminRepository {
  Failure? statusFailure;
  final calls = <String>[];
  final tokens = <String?>[];
  final statsCalls = <String>[];

  @override
  Future<AdminUsersPage> listUsers(
      {String? status, int limit = 50, String? nextToken}) async {
    calls.add('list:$status:$limit');
    tokens.add(nextToken);
    return nextToken == null
        ? AdminUsersPage([user('a'), user('b')], 'tok1')
        : AdminUsersPage([user('c')], null);
  }

  @override
  Future<AdminUser> setUserStatus(String userSub, String status,
      {String? reason}) async {
    calls.add('status:$userSub:$status:${reason ?? ''}');
    if (statusFailure != null) throw statusFailure!;
    return user(userSub, status: status);
  }

  @override
  Future<AdminStats> stats(DateRange range, {String? userSub}) async {
    statsCalls.add('${userSub ?? 'global'}:${range.fromParam}:${range.toParam}');
    return const AdminStats(from: 'f', to: 't', casesCreated: 7);
  }

  @override
  Future<SyncPage<SyncStatusRow>> syncStatus() async =>
      const SyncPage<SyncStatusRow>([], null);

  @override
  Future<SyncPage<SyncedCaseRow>> syncCases(
          {String? status, int limit = 25, String? nextToken}) async =>
      const SyncPage<SyncedCaseRow>([], null);

  @override
  Future<SyncPage<SyncErrorRow>> syncErrors(
          {String? state, int limit = 25, String? nextToken}) async =>
      const SyncPage<SyncErrorRow>([], null);
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('users: load more sends nextToken and appends', () async {
    final repo = FakeAdminRepo();
    final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
    await settle();
    expect(bloc.state.users.items.length, 2);
    bloc.add(AdminUsersLoadMore(bloc.state.users.nextToken!));
    await settle();
    expect(repo.tokens, [null, 'tok1']);
    expect(bloc.state.users.items.map((u) => u.userSub), ['a', 'b', 'c']);
    expect(bloc.state.users.hasMore, isFalse);
    await bloc.close();
  });

  test('users: filter and limit are sent, limit is clamped', () async {
    final repo = FakeAdminRepo();
    final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
    await settle();
    bloc.add(const AdminUsersStatusFilterChanged('DISABLED'));
    await settle();
    bloc.add(const AdminUsersLimitChanged(500));
    await settle();
    expect(repo.calls, ['list:null:50', 'list:DISABLED:50', 'list:DISABLED:100']);
    await bloc.close();
  });

  test('users: toggle updates the displayed user', () async {
    final repo = FakeAdminRepo();
    final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
    await settle();
    bloc.add(const AdminUsersStatusToggled('a', 'DISABLED', reason: ' abuse '));
    await settle();
    expect(repo.calls.last, 'status:a:DISABLED:abuse');
    expect(bloc.state.users.items.first.status, 'DISABLED');
    expect(bloc.state.users.items.last.status, 'ENABLED');
    await bloc.close();
  });

  test('users: CANNOT_DISABLE_SELF, LAST_ADMIN and 502 keep the status',
      () async {
    for (final f in <Failure>[
      const CannotDisableSelfFailure(message: 'x'),
      const LastAdminFailure(message: 'x'),
      const ServerFailure(status: 502, step: 'cognito'),
    ]) {
      final repo = FakeAdminRepo()..statusFailure = f;
      final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
      await settle();
      bloc.add(const AdminUsersStatusToggled('a', 'DISABLED'));
      await settle();
      expect(bloc.state.actionFailure, f);
      expect(bloc.state.users.items.first.status, 'ENABLED');
      expect(bloc.state.busySub, isNull);
      await bloc.close();
    }
  });

  test('users: reason longer than 500 characters does not call the API',
      () async {
    final repo = FakeAdminRepo();
    final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
    await settle();
    bloc.add(AdminUsersStatusToggled('a', 'DISABLED', reason: 'x' * 501));
    await settle();
    expect(repo.calls.where((c) => c.startsWith('status')), isEmpty);
    await bloc.close();
  });

  test('stats: default range is 30 days; invalid ranges do not call the API',
      () async {
    final repo = FakeAdminRepo();
    final bloc = AdminStatsBloc(repo,
        userSub: 'u1', today: DateTime.utc(2025, 3, 31))
      ..add(const AdminStatsLoaded());
    await settle();
    expect(repo.statsCalls, ['u1:2025-03-01:2025-03-31']);
    bloc.add(AdminStatsRangeChanged(
        DateRange(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 4, 4))));
    await settle();
    expect(bloc.state.rangeError, 'rangeTooLong');
    bloc.add(AdminStatsRangeChanged(
        DateRange(DateTime.utc(2025, 2, 2), DateTime.utc(2025, 2, 1))));
    await settle();
    expect(bloc.state.rangeError, 'rangeOrder');
    expect(repo.statsCalls.length, 1);
    bloc.add(AdminStatsRangeChanged(
        DateRange(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 4, 3))));
    await settle();
    expect(repo.statsCalls.length, 2);
    expect(bloc.state.rangeError, isNull);
    await bloc.close();
  });

  // Redesign: screens read AppTokens, so the host needs the app theme.
  Widget host(Widget child) => MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      );

  testWidgets('users screen: confirm dialog, then status shown; no document',
      (tester) async {
    final repo = FakeAdminRepo();
    await tester.pumpWidget(host(RepositoryProviderHost(
        repo: repo, child: AdminUsersScreen(onOpenUserStats: (_) {}))));
    await tester.pumpAndSettle();
    expect(find.text('Name a'), findsOneWidget);
    expect(find.textContaining('document'), findsNothing);
    await tester.tap(find.byKey(const Key('admin-toggle-a')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('admin-reason')), 'because');
    await tester.tap(find.byKey(const Key('admin-dialog-confirm')));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'status:a:DISABLED:because');
    expect(find.text('Disabled'), findsOneWidget);
  });

  testWidgets('users screen: cancel does not call the API', (tester) async {
    final repo = FakeAdminRepo();
    await tester.pumpWidget(host(RepositoryProviderHost(
        repo: repo, child: AdminUsersScreen(onOpenUserStats: (_) {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-toggle-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-dialog-cancel')));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('status')), isEmpty);
  });

  testWidgets('stats screen: shows counters and a field error for >92 days',
      (tester) async {
    final repo = FakeAdminRepo();
    await tester.pumpWidget(host(RepositoryProviderHost(
        repo: repo, child: const AdminStatsScreen())));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stat-casesCreated')), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('admin-range-from')), '2020-01-01');
    await tester.enterText(find.byKey(const Key('admin-range-to')), '2020-12-31');
    await tester.tap(find.byKey(const Key('admin-range-apply')));
    await tester.pumpAndSettle();
    expect(find.text('The range cannot be longer than 92 days.'),
        findsOneWidget);
    expect(repo.statsCalls.length, 1);
  });
}

/// Provides the repository to the screens under test.
class RepositoryProviderHost extends StatelessWidget {
  const RepositoryProviderHost(
      {super.key, required this.repo, required this.child});
  final AdminRepository repo;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      RepositoryProvider<AdminRepository>.value(value: repo, child: child);
}
