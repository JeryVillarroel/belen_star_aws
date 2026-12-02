import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/features/admin/bloc/admin_stats_bloc.dart';
import 'package:belen_star/features/admin/bloc/admin_users_bloc.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';

AdminUser _u(String sub, {String status = 'ENABLED'}) => AdminUser(
      userSub: sub,
      fullName: 'N $sub',
      email: '$sub@x.com',
      phone: '+50212345678',
      country: 'GT',
      profile: 'Denunciante',
      status: status,
      whatsappVerified: true,
    );

class _Repo implements AdminRepository {
  Failure? statusFailure;
  final statusCalls = <String>[];
  final tokens = <String?>[];
  final statsCalls = <String>[];

  @override
  Future<AdminUsersPage> listUsers(
      {String? status, int limit = 50, String? nextToken}) async {
    tokens.add(nextToken);
    return switch (nextToken) {
      null => AdminUsersPage([_u('a'), _u('b')], 't1'),
      't1' => AdminUsersPage([_u('c')], 't2'),
      _ => AdminUsersPage([_u('d')], null),
    };
  }

  @override
  Future<AdminUser> setUserStatus(String userSub, String status,
      {String? reason}) async {
    statusCalls.add(userSub);
    if (statusFailure != null) throw statusFailure!;
    return _u(userSub, status: status);
  }

  @override
  Future<AdminStats> stats(DateRange range, {String? userSub}) async {
    statsCalls.add('${range.fromParam}:${range.toParam}');
    return const AdminStats(from: 'f', to: 't');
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

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

class _Tokens implements TokenRefresher {
  @override
  String? get idToken => 'tok';
  @override
  bool get canRefresh => false;
  @override
  Future<String> refresh() async => throw Exception();
  @override
  void onSessionExpired() {}
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.replies);
  final List<(int, Object)> replies;
  final seen = <RequestOptions>[];
  final bodies = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s,
      Future<void>? c) async {
    seen.add(o);
    final b = <int>[];
    if (s != null) {
      await for (final chunk in s) {
        b.addAll(chunk);
      }
    }
    bodies.add(utf8.decode(b));
    final (status, body) = replies.removeAt(0);
    return ResponseBody.fromString(jsonEncode(body), status,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('AdminUsersBloc', () {
    for (final f in <Failure>[
      const LastAdminFailure(message: 'x'),
      const CannotDisableSelfFailure(message: 'x'),
    ]) {
      test('${f.code} keeps the status unchanged', () async {
        final repo = _Repo()..statusFailure = f;
        final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
        await _settle();
        bloc.add(const AdminUsersStatusToggled('a', 'DISABLED'));
        await _settle();
        expect(bloc.state.actionFailure, f);
        expect(bloc.state.users.items.map((u) => u.status),
            ['ENABLED', 'ENABLED']);
        await bloc.close();
      });
    }

    test('502 surfaces the step and keeps the status', () async {
      final repo = _Repo()
        ..statusFailure = const ServerFailure(status: 502, step: 'cognito');
      final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
      await _settle();
      bloc.add(const AdminUsersStatusToggled('b', 'DISABLED'));
      await _settle();
      final f = bloc.state.actionFailure as ServerFailure;
      expect(f.status, 502);
      expect(f.step, 'cognito');
      expect(bloc.state.users.items.last.status, 'ENABLED');
      await bloc.close();
    });

    test('load more accumulates across pages using nextToken', () async {
      final repo = _Repo();
      final bloc = AdminUsersBloc(repo)..add(const AdminUsersLoaded());
      await _settle();
      bloc.add(AdminUsersLoadMore(bloc.state.users.nextToken!));
      await _settle();
      bloc.add(AdminUsersLoadMore(bloc.state.users.nextToken!));
      await _settle();
      expect(repo.tokens, [null, 't1', 't2']);
      expect(bloc.state.users.items.map((u) => u.userSub),
          ['a', 'b', 'c', 'd']);
      expect(bloc.state.users.hasMore, isFalse);
      await bloc.close();
    });
  });

  group('AdminStatsBloc range validation', () {
    test('>92 days and from>to make no API call', () async {
      final repo = _Repo();
      final bloc = AdminStatsBloc(repo, today: DateTime.utc(2025, 3, 31))
        ..add(const AdminStatsLoaded());
      await _settle();
      expect(repo.statsCalls.length, 1);
      bloc.add(AdminStatsRangeChanged(
          DateRange(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 4, 4))));
      await _settle();
      expect(bloc.state.rangeError, 'rangeTooLong');
      bloc.add(AdminStatsRangeChanged(
          DateRange(DateTime.utc(2025, 2, 2), DateTime.utc(2025, 2, 1))));
      await _settle();
      expect(bloc.state.rangeError, 'rangeOrder');
      expect(repo.statsCalls.length, 1);
      await bloc.close();
    });
  });

  group('ApiAdminRepository over Dio adapter', () {
    late _Adapter a;
    late ApiAdminRepository repo;

    ApiAdminRepository build(List<(int, Object)> replies) {
      a = _Adapter(replies);
      return ApiAdminRepository(ApiClient(
          tokens: _Tokens(),
          baseUrl: 'https://api.example.com/prod',
          adapter: a,
          logEnabled: false));
    }

    test('listUsers sends query params and drops document', () async {
      repo = build([
        (
          200,
          {
            'items': [
              {
                'userSub': 'a',
                'fullName': 'Ana',
                'email': 'a@x.com',
                'phone': '+502',
                'country': 'GT',
                'profile': 'Denunciante',
                'status': 'ENABLED',
                'whatsappVerified': true,
                'document': '1234567890101',
              }
            ],
            'nextToken': 'tok',
          }
        ),
      ]);
      final page =
          await repo.listUsers(status: 'DISABLED', limit: 25, nextToken: 'abc');
      final o = a.seen.single;
      expect(o.method, 'GET');
      expect(o.path, endsWith('/admin/users'));
      expect(o.queryParameters,
          {'status': 'DISABLED', 'limit': '25', 'nextToken': 'abc'});
      expect(page.nextToken, 'tok');
      expect(page.items.single.userSub, 'a');
      expect(page.items.single.toJson().containsKey('document'), isFalse);
    });

    test('setUserStatus PUTs status and reason', () async {
      repo = build([
        (200, {'userSub': 'u/1', 'status': 'DISABLED'}),
      ]);
      final u = await repo.setUserStatus('u1', 'DISABLED', reason: 'abuse');
      final o = a.seen.single;
      expect(o.method, 'PUT');
      expect(o.path, endsWith('/admin/users/u1/status'));
      expect(jsonDecode(a.bodies.single),
          {'status': 'DISABLED', 'reason': 'abuse'});
      expect(u.status, 'DISABLED');
    });

    test('setUserStatus maps 409 LAST_ADMIN and 502 step', () async {
      repo = build([
        (409, {'code': 'LAST_ADMIN', 'error': 'no'}),
        (502, {'step': 'cognito', 'detail': 'secret'}),
      ]);
      await expectLater(repo.setUserStatus('u1', 'DISABLED'),
          throwsA(isA<LastAdminFailure>()));
      await expectLater(
          repo.setUserStatus('u1', 'DISABLED'),
          throwsA(isA<ServerFailure>()
              .having((f) => f.step, 'step', 'cognito')));
      expect(jsonDecode(a.bodies.first), {'status': 'DISABLED'});
    });

    test('stats uses from/to for global and per-user routes', () async {
      repo = build([
        (200, {'from': 'f', 'to': 't'}),
        (200, {'from': 'f', 'to': 't'}),
      ]);
      final r = DateRange(DateTime.utc(2025, 3, 1), DateTime.utc(2025, 3, 31));
      await repo.stats(r);
      await repo.stats(r, userSub: 'u1');
      expect(a.seen[0].path, endsWith('/admin/stats'));
      expect(a.seen[1].path, endsWith('/admin/users/u1/stats'));
      for (final o in a.seen) {
        expect(o.queryParameters, {'from': '2025-03-01', 'to': '2025-03-31'});
      }
    });
  });
}
