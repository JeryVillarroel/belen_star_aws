import 'dart:convert';
import 'dart:typed_data';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

CognitoClient _client(_Adapter a) {
  final dio = Dio()..httpClientAdapter = a;
  return CognitoClient(dio,
      clientId: 'cid',
      endpoint: 'https://cognito.test/',
      now: () => DateTime.utc(2025, 1, 1));
}

void main() {
  const data = SignUpData(
      fullName: 'Ana',
      email: 'a@b.co',
      phone: '+5491112345678',
      country: 'AR',
      profile: 'Denunciante');

  test('sign-up attributes omit empty document', () {
    final names = CognitoClient.signUpAttributes(data).map((e) => e['Name']);
    expect(names, ['name', 'email', 'phone_number', 'custom:country', 'custom:profile']);
    final withDoc = CognitoClient.signUpAttributes(const SignUpData(
        fullName: 'A', email: 'e', phone: 'p', country: 'AR', profile: 'Reportador', document: 'X1'));
    expect(withDoc.last, {'Name': 'custom:document', 'Value': 'X1'});
  });

  test('signIn uses USER_PASSWORD_AUTH and builds a Session', () async {
    final a = _Adapter(200, {
      'AuthenticationResult': {
        'IdToken': 'i',
        'AccessToken': 'a',
        'RefreshToken': 'r',
        'ExpiresIn': 3600
      }
    });
    final s = await _client(a).signIn('a@b.co', 'pw');
    expect(a.last!.headers['X-Amz-Target'],
        'AWSCognitoIdentityProviderService.InitiateAuth');
    expect((jsonDecode(a.last!.data as String) as Map)['AuthFlow'], 'USER_PASSWORD_AUTH');
    expect(s.expiresAt, DateTime.utc(2025, 1, 1, 1));
    expect(s.refreshToken, 'r');
  });

  test('signIn failure hides whether the email exists', () async {
    final a = _Adapter(400, {'__type': 'UserNotFoundException', 'message': 'x'});
    expect(
        () => _client(a).signIn('a@b.co', 'pw'),
        throwsA(isA<CognitoException>().having(
            (e) => e.message, 'message', CognitoClient.genericSignInMessage)));
  });

  test('refresh keeps the refresh token', () async {
    final a = _Adapter(200, {
      'AuthenticationResult': {'IdToken': 'i2', 'AccessToken': 'a2', 'ExpiresIn': 60}
    });
    final s = await _client(a).refresh('old');
    expect(s.refreshToken, 'old');
    expect(s.idToken, 'i2');
  });

  test('error type is parsed from __type', () async {
    final a = _Adapter(400, {
      '__type': 'com.amazon#CodeMismatchException',
      'message': 'bad code'
    });
    expect(() => _client(a).confirmSignUp('e', '1'),
        throwsA(isA<CognitoException>().having((e) => e.type, 'type', 'CodeMismatchException')));
  });

  group('SessionStore', () {
    final now = DateTime.utc(2025, 1, 1);
    Session s(DateTime exp, {String refresh = 'r'}) => Session(
        idToken: 'i', accessToken: 'a', refreshToken: refresh, expiresAt: exp);

    test('round trip and no password key', () async {
      final kv = InMemoryKeyValueStore();
      final store = SessionStore(kv);
      final session = s(now.add(const Duration(hours: 1)));
      await store.save(session);
      expect(await store.load(), session);
      expect(kv.data.keys, ['bs.session']);
      expect(kv.data['bs.session']!.toLowerCase(), isNot(contains('password')));
      await store.clear();
      expect(await store.load(), isNull);
    });

    test('corrupt JSON loads as null', () async {
      final store = SessionStore(InMemoryKeyValueStore({'bs.session': '{x'}));
      expect(await store.load(), isNull);
    });

    test('restore decision', () {
      expect(SessionStore.decide(null, now), RestoreDecision.none);
      expect(SessionStore.decide(s(now.add(const Duration(hours: 1))), now),
          RestoreDecision.useAsIs);
      expect(SessionStore.decide(s(now.subtract(const Duration(hours: 1))), now),
          RestoreDecision.refresh);
      expect(
          SessionStore.decide(
              s(now.subtract(const Duration(hours: 1)), refresh: ''), now),
          RestoreDecision.none);
    });
  });
}
