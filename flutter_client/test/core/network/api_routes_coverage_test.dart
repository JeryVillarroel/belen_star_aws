import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/network/api_routes.dart';

void main() {
  final List<dynamic> routes =
      jsonDecode(File('../api_gateway/routes.json').readAsStringSync()) as List<dynamic>;

  test('every route in routes.json is declared in ApiRoutes with the same auth flag', () {
    expect(routes, isNotEmpty);
    for (final dynamic r in routes) {
      final Iterable<ApiRoute> matches = ApiRoutes.all
          .where((ApiRoute x) => x.method == r['method'] && x.path == r['path']);
      expect(matches.length, 1, reason: 'missing or duplicate: ${r['method']} ${r['path']}');
      expect(matches.single.auth, r['auth'], reason: 'auth mismatch: ${r['method']} ${r['path']}');
    }
  });

  test('ApiRoutes declares no route absent from routes.json', () {
    expect(ApiRoutes.all.length, routes.length);
  });
}
