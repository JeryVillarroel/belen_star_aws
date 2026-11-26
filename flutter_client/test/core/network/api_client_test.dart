import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/token_refresher.dart';

class _Tokens implements TokenRefresher {
  String token = 'old';
  int refreshes = 0;
  bool expired = false;
  bool failRefresh = false;
  @override
  String? get idToken => token;
  @override
  bool get canRefresh => true;
  @override
  Future<String> refresh() async {
    refreshes++;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (failRefresh) throw Exception('x');
    return token = 'new';
  }

  @override
  void onSessionExpired() => expired = true;
}

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> seen = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add(o);
    final bool ok = o.headers['Authorization'] == 'new' || o.uri.path.contains('public');
    return ResponseBody.fromString(jsonEncode(ok ? {'ok': true} : {'error': 'no'}), ok ? 200 : 401,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const String base = 'https://api.example.com/prod';

  test('ApiRoutes matches routes.json', () {
    final List<dynamic> json = jsonDecode(File('../api_gateway/routes.json').readAsStringSync());
    expect(ApiRoutes.all.length, json.length);
    for (final dynamic r in json) {
      final ApiRoute m = ApiRoutes.all.singleWhere((ApiRoute x) => x.method == r['method'] && x.path == r['path']);
      expect(m.auth, r['auth']);
    }
  });

  test('public route has no Authorization', () async {
    final _Adapter a = _Adapter();
    final ApiClient c = ApiClient(tokens: _Tokens(), baseUrl: base, adapter: a, logEnabled: false);
    await c.call<dynamic>(ApiRoutes.publicCases);
    expect(a.seen.single.headers.containsKey('Authorization'), isFalse);
  });

  test('concurrent 401s trigger one refresh and one replay each', () async {
    final _Adapter a = _Adapter();
    final _Tokens t = _Tokens();
    final ApiClient c = ApiClient(tokens: t, baseUrl: base, adapter: a, logEnabled: false);
    final List<Response<dynamic>> r = await Future.wait(<Future<Response<dynamic>>>[
      c.call<dynamic>(ApiRoutes.listCases),
      c.call<dynamic>(ApiRoutes.getMe),
    ]);
    expect(r.map((Response<dynamic> e) => e.statusCode), everyElement(200));
    expect(t.refreshes, 1);
    expect(a.seen.length, 4);
  });

  test('refresh failure yields SessionExpiredFailure and clears session', () async {
    final _Tokens t = _Tokens()..failRefresh = true;
    final ApiClient c = ApiClient(tokens: t, baseUrl: base, adapter: _Adapter(), logEnabled: false);
    await expectLater(c.call<dynamic>(ApiRoutes.listCases), throwsA(isA<SessionExpiredFailure>()));
    expect(t.expired, isTrue);
  });

  test('HTTP URL is rejected and S3 Dio sends no Authorization', () async {
    final _Adapter a = _Adapter();
    final Dio s3 = createS3Dio(adapter: a, logEnabled: false);
    await expectLater(s3.put<dynamic>('http://x.com/a', data: 'a'), throwsA(isA<DioException>()));
    expect(a.seen, isEmpty);
    await s3.put<dynamic>('https://bucket.s3.amazonaws.com/public/a', data: 'a');
    expect(a.seen.single.headers.containsKey('Authorization'), isFalse);
  });
}
