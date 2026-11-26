import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:glados/glados.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/interceptors/interceptors.dart';
import 'package:belen_star/core/network/token_refresher.dart';

final _cfg = ExploreConfig(numRuns: 150);

class _Tokens implements TokenRefresher {
  @override
  String? get idToken => 'id-token-123';
  @override
  bool get canRefresh => false;
  @override
  Future<String> refresh() async => throw StateError('no refresh');
  @override
  void onSessionExpired() {}
}

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> seen = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add(o);
    return ResponseBody.fromString('{}', 200,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

const String _base = 'https://api.example.com/prod';
const List<String> _foreignHosts = <String>[
  'bucket.s3.amazonaws.com',
  'cognito-idp.us-east-1.amazonaws.com',
  'other.example.org',
];

bool _hasAuth(RequestOptions o) =>
    o.headers.keys.any((k) => k.toLowerCase() == 'authorization');

String _path(ApiRoute r, int n) => r.build(<String, String>{
      'caseId': 'c$n',
      'channel': 'whatsapp',
      'userSub': 'u$n',
    });

void main() {
  // Feature: flutter-web-client, Property 6: Authorization header and HTTPS rule
  // **Validates: Requirements 4.1, 4.2, 12.8, 17.1**
  Glados2(any.intInRange(0, ApiRoutes.all.length), any.intInRange(0, 1000), _cfg)
      .test('API host: Authorization present iff route.auth', (i, n) async {
    final route = ApiRoutes.all[i];
    final a = _Adapter();
    final c = ApiClient(
        tokens: _Tokens(), baseUrl: _base, adapter: a, logEnabled: false);
    await c.dio.request<dynamic>(
      _path(route, n),
      options: Options(
          method: route.method, extra: {kExtraAuth: route.auth}),
    );
    expect(a.seen, hasLength(1));
    expect(_hasAuth(a.seen.single), route.auth);
    if (route.auth) {
      expect(a.seen.single.headers['Authorization'], 'id-token-123');
    }
  });

  Glados3(any.intInRange(0, ApiRoutes.all.length),
          any.intInRange(0, _foreignHosts.length), any.intInRange(0, 1000), _cfg)
      .test('foreign hosts (S3, Cognito) never get Authorization',
          (i, h, n) async {
    final route = ApiRoutes.all[i];
    final a = _Adapter();
    final c = ApiClient(
        tokens: _Tokens(), baseUrl: _base, adapter: a, logEnabled: false);
    await c.dio.request<dynamic>(
      'https://${_foreignHosts[h]}${_path(route, n)}',
      options: Options(method: route.method, extra: {kExtraAuth: true}, headers: {
        'Authorization': 'leaked',
      }),
    );
    expect(a.seen, hasLength(1));
    expect(_hasAuth(a.seen.single), isFalse);
  });

  Glados3(any.intInRange(0, ApiRoutes.all.length),
          any.intInRange(0, _foreignHosts.length + 1), any.intInRange(0, 3), _cfg)
      .test('no non-https request is ever sent; absolute non-https URLs rejected',
          (i, h, s) async {
    final route = ApiRoutes.all[i];
    final scheme = <String>['http', 'ftp', 'ws'][s];
    final host = h == 0 ? 'api.example.com' : _foreignHosts[h - 1];
    final url = '$scheme://$host${_path(route, 1)}';
    final a = _Adapter();
    final c = ApiClient(
        tokens: _Tokens(), baseUrl: _base, adapter: a, logEnabled: false);

    // ApiClient: Dio treats only `http(s):` as absolute; other strings are
    // appended to the HTTPS base URL. Either way nothing non-https is sent.
    bool rejected = false;
    try {
      await c.dio.request<dynamic>(url,
          options:
              Options(method: route.method, extra: {kExtraAuth: route.auth}));
    } on DioException {
      rejected = true;
    }
    if (scheme == 'http') expect(rejected, isTrue);
    expect(a.seen.every((o) => o.uri.scheme == 'https'), isTrue);
    if (scheme == 'http') expect(a.seen, isEmpty);

    // S3 Dio has no base URL, so every non-https URL is absolute and rejected.
    final b = _Adapter();
    final s3 = createS3Dio(adapter: b, logEnabled: false);
    bool rejected2 = false;
    try {
      await s3.put<dynamic>(url, data: 'a');
    } on DioException {
      rejected2 = true;
    }
    expect(rejected2, isTrue);
    expect(b.seen, isEmpty);
  });
}



