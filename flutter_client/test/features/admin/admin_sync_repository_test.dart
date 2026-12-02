import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';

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

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    seen.add(o);
    final (status, body) = replies.removeAt(0);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Adapter a;

  ApiAdminRepository build(List<(int, Object)> replies) {
    a = _Adapter(replies);
    return ApiAdminRepository(
      ApiClient(
        tokens: _Tokens(),
        baseUrl: 'https://api.example.com/prod',
        adapter: a,
        logEnabled: false,
      ),
    );
  }

  group('syncStatus', () {
    test('GETs the status route without query and parses queriedAt', () async {
      final repo = build([
        (
          200,
          {
            'items': [
              {'entity': 'CASE', 'rowsApplied': 3, 'pendingErrors': 1},
            ],
            'queriedAt': '2025-03-01T10:00:00Z',
          },
        ),
      ]);
      final page = await repo.syncStatus();
      final o = a.seen.single;
      expect(o.method, 'GET');
      expect(o.path, endsWith('/admin/sync/status'));
      expect(o.queryParameters, isEmpty);
      expect(page.items.single.entity, 'CASE');
      expect(page.items.single.pendingErrors, 1);
      expect(page.nextToken, isNull);
      expect(page.queriedAt, DateTime.utc(2025, 3, 1, 10));
    });
  });

  group('syncCases', () {
    test('sends status, limit and nextToken; returns nextToken', () async {
      final repo = build([
        (
          200,
          {
            'items': [
              {
                'caseId': 'c1',
                'status': 'ACTIVE',
                'personFullName': 'Ana',
                'createdAt': '2025-01-01T00:00:00Z',
                'sightingsCount': 2,
              },
            ],
            'nextToken': 'n2',
            'queriedAt': '2025-03-01T10:00:00Z',
          },
        ),
      ]);
      final page = await repo.syncCases(
        status: 'ACTIVE',
        limit: 10,
        nextToken: 'n1',
      );
      final o = a.seen.single;
      expect(o.path, endsWith('/admin/sync/cases'));
      expect(o.queryParameters, {
        'status': 'ACTIVE',
        'limit': '10',
        'nextToken': 'n1',
      });
      expect(page.items.single.caseId, 'c1');
      expect(page.items.single.sightingsCount, 2);
      expect(page.nextToken, 'n2');
      expect(page.queriedAt, isNotNull);
    });

    test('omits empty filters and defaults limit to 25', () async {
      final repo = build([
        (200, {'items': []}),
      ]);
      final page = await repo.syncCases(status: '', nextToken: '');
      expect(a.seen.single.queryParameters, {'limit': '25'});
      expect(page.items, isEmpty);
      expect(page.nextToken, isNull);
    });
  });

  group('syncErrors', () {
    test('sends state, limit and nextToken; returns nextToken', () async {
      final repo = build([
        (
          200,
          {
            'items': [
              {
                'errorId': 7,
                'sourceTable': 'CASES',
                'createdAt': '2025-01-01T00:00:00Z',
                'state': 'PENDING',
              },
            ],
            'nextToken': 'e2',
            'queriedAt': '2025-03-01T10:00:00Z',
          },
        ),
      ]);
      final page = await repo.syncErrors(
        state: 'PENDING',
        limit: 50,
        nextToken: 'e1',
      );
      final o = a.seen.single;
      expect(o.path, endsWith('/admin/sync/errors'));
      expect(o.queryParameters, {
        'state': 'PENDING',
        'limit': '50',
        'nextToken': 'e1',
      });
      expect(page.items.single.errorId, 7);
      expect(page.nextToken, 'e2');
      expect(page.queriedAt, DateTime.utc(2025, 3, 1, 10));
    });

    test('omits absent filters and defaults limit to 25', () async {
      final repo = build([
        (200, {'items': []}),
      ]);
      await repo.syncErrors();
      expect(a.seen.single.queryParameters, {'limit': '25'});
    });
  });

  group('failure mapping', () {
    final cases = <(int, String, Matcher)>[
      (503, 'SYNC_DISABLED', isA<SyncDisabledFailure>()),
      (503, 'ORACLE_UNAVAILABLE', isA<OracleUnavailableFailure>()),
      (502, 'ORACLE_QUERY_FAILED', isA<OracleQueryFailedFailure>()),
      (504, 'ORACLE_TIMEOUT', isA<OracleTimeoutFailure>()),
    ];
    for (final (status, code, matcher) in cases) {
      final reply = <(int, Object)> [(status, {'code': code, 'detail': 'secret'})];
      test('$code maps on all three sync calls', () async {
        var repo = build([...reply]);
        await expectLater(repo.syncStatus(), throwsA(matcher));
        repo = build([...reply]);
        await expectLater(repo.syncCases(), throwsA(matcher));
        repo = build([...reply]);
        await expectLater(repo.syncErrors(), throwsA(matcher));
      });
    }
  });
}
