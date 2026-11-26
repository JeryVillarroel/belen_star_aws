import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:glados/glados.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';

class _Tokens implements TokenRefresher {
  _Tokens(this.failRefresh);
  final bool failRefresh;
  int refreshes = 0;
  bool expired = false;
  String token = 'old';
  @override
  String? get idToken => token;
  @override
  bool get canRefresh => true;
  @override
  Future<String> refresh() async {
    refreshes++;
    if (failRefresh) throw Exception('refresh failed');
    return token = 'new';
  }

  @override
  void onSessionExpired() => expired = true;
}

/// Replies with the scripted statuses in order (first is always 401);
/// the last status repeats if the script runs out.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.statuses);
  final List<int> statuses;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final int status = statuses[calls < statuses.length ? calls : statuses.length - 1];
    calls++;
    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{'ok': status < 400}),
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  // Feature: flutter-web-client, Property 7: Refresh and replay at most once
  // **Validates: Requirements 4.3, 4.4**
  Glados2(
    any.list(any.choose(<int>[200, 201, 401, 403, 404, 500, 502])),
    any.bool,
    ExploreConfig(numRuns: 150),
  ).test('at most one refresh and one replay per request', (tail, failRefresh) async {
    final List<int> script = <int>[401, ...tail];
    final _ScriptedAdapter adapter = _ScriptedAdapter(script);
    final _Tokens tokens = _Tokens(failRefresh);
    final ApiClient client = ApiClient(
      tokens: tokens,
      baseUrl: 'https://api.example.com/prod',
      adapter: adapter,
      logEnabled: false,
    );

    Object? error;
    Response<dynamic>? response;
    try {
      response = await client.call<dynamic>(ApiRoutes.listCases);
    } catch (e) {
      error = e;
    }

    expect(tokens.refreshes, 1);
    if (failRefresh) {
      expect(adapter.calls, 1, reason: 'original must not be replayed');
      expect(error, isA<SessionExpiredFailure>());
      expect(tokens.expired, isTrue);
    } else {
      expect(adapter.calls, 2, reason: 'exactly one replay');
      final int replayStatus = script.length > 1 ? script[1] : 401;
      if (replayStatus < 400) {
        expect(response?.statusCode, replayStatus);
      } else {
        expect(error, isA<Failure>());
        expect(tokens.refreshes, 1, reason: 'no second refresh on a 401 replay');
      }
    }
  });
}
