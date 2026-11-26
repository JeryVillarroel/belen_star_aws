import 'dart:convert';

import 'package:belen_star/core/auth/jwt.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:glados/glados.dart';

String _b64(String s) => base64Url.encode(utf8.encode(s)).replaceAll('=', '');

String _token(Object? groups) =>
    '${_b64('{"alg":"none"}')}.${_b64(jsonEncode({'sub': 'u', 'cognito:groups': groups}))}.sig';

const _known = ['Administrador', 'Policia', 'Denunciante', 'Reportador'];

void main() {
  final names = any.list(any.choose([..._known, 'admin', 'policia', '', 'X', 'Reportador ']));

  // Feature: flutter-web-client, Property 12: ID token group extraction
  // **Validates: Requirements 5.7**
  Glados(names, ExploreConfig(numRuns: 200))
      .test('decoding returns exactly the recognized groups of the claim', (list) {
    final expected = {
      for (final n in list)
        if (_known.contains(n)) ProfileGroup.values.firstWhere((g) => g.claimName == n),
    };
    expect(Jwt.groupsOf(_token(list)), expected);
  });

  // Feature: flutter-web-client, Property 12: ID token group extraction
  // **Validates: Requirements 5.7**
  Glados(any.letterOrDigits, ExploreConfig(numRuns: 200))
      .test('arbitrary strings never throw and yield no groups', (s) {
    expect(Jwt.groupsOf(s), isEmpty);
    expect(Jwt.groupsOf('a.$s.c'), isEmpty);
    expect(Jwt.groupsOf('a.${_b64(s)}.c'), isEmpty);
  });

  // Feature: flutter-web-client, Property 12: ID token group extraction
  // **Validates: Requirements 5.7**
  test('structurally malformed tokens yield empty set', () {
    expect(Jwt.groupsOf(null), isEmpty);
    expect(Jwt.groupsOf(''), isEmpty);
    expect(Jwt.groupsOf('a.b'), isEmpty);
    expect(Jwt.groupsOf('a.b.c.d'), isEmpty);
    expect(Jwt.groupsOf('a.!!!.c'), isEmpty);
    expect(Jwt.groupsOf('a.${_b64('[1]')}.c'), isEmpty);
    expect(Jwt.groupsOf(_token('Administrador')), isEmpty);
    expect(Jwt.groupsOf(_token([1, null, 'Policia'])), {ProfileGroup.policia});
  });
}
