import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/token_refresher.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_navigation.dart';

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
  RequestOptions? seen;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen = o;
    return ResponseBody.fromString(
        jsonEncode({
          'items': [
            {'caseId': 'x', 'fullName': 'Xi', 'distanceKm': 1.2}
          ],
          'count': 1
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('ApiPortalRepository sends no Authorization and parses items', () async {
    final a = _Adapter();
    final api = ApiClient(
        tokens: _Tokens(), baseUrl: 'https://api.example.com/prod', adapter: a, logEnabled: false);
    final list = await ApiPortalRepository(api).fetch(lat: 1, lon: 2, limit: 7);
    expect(a.seen!.headers.containsKey('Authorization'), isFalse);
    expect(a.seen!.queryParameters, {'limit': '7', 'lat': '1.0', 'lon': '2.0'});
    expect(list.single.distanceKm, 1.2);
  });

  group('reportSightingLocation', () {
    test('with session goes to the form', () {
      expect(reportSightingLocation(hasSession: true, caseId: 'c1'), '/cases/c1/sightings/new');
    });
    test('without session goes to login with returnTo', () {
      final loc = reportSightingLocation(hasSession: false, caseId: 'c1');
      expect(Uri.parse(loc).path, '/login');
      expect(Uri.parse(loc).queryParameters['returnTo'], '/cases/c1/sightings/new');
    });
  });
}
