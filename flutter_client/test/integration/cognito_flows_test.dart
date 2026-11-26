import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records requests and replies with queued responses.
class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<Map<String, dynamic>> bodies = [];
  final List<ResponseBody Function()> _queue = [];

  void replyJson(Map<String, dynamic> json, {int status = 200}) {
    _queue.add(() => ResponseBody.fromString(jsonEncode(json), status,
        headers: {
          Headers.contentTypeHeader: ['application/x-amz-json-1.1']
        }));
  }

  void replyNetworkError() {
    _queue.add(() => throw const SocketLikeError());
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final d = options.data;
    bodies.add(d is String ? Map<String, dynamic>.from(jsonDecode(d) as Map) : (d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{}));
    try {
      return _queue.removeAt(0)();
    } on SocketLikeError {
      throw DioException(
          requestOptions: options, type: DioExceptionType.connectionError);
    }
  }

  @override
  void close({bool force = false}) {}
}

class SocketLikeError implements Exception {
  const SocketLikeError();
}

void main() {
  late _Adapter adapter;
  late CognitoClient client;
  final fixedNow = DateTime.utc(2024, 1, 1, 12);

  setUp(() {
    adapter = _Adapter();
    final dio = Dio()..httpClientAdapter = adapter;
    client = CognitoClient(dio,
        clientId: 'client123',
        endpoint: 'https://cognito-idp.test/',
        now: () => fixedNow);
  });

  void expectTarget(String op) {
    final r = adapter.requests.last;
    expect(r.method, 'POST');
    expect(r.headers['X-Amz-Target'], 'AWSCognitoIdentityProviderService.$op');
    expect(r.headers['Content-Type'], 'application/x-amz-json-1.1');
    expect(r.contentType, 'application/x-amz-json-1.1');
  }

  test('signUp sends attributes and parses result (Req 5.3)', () async {
    adapter.replyJson({'UserConfirmed': false, 'UserSub': 'sub-1'});
    final res = await client.signUp(
        const SignUpData(
            fullName: 'Ana Perez',
            email: 'ana@x.com',
            phone: '+51999999999',
            country: 'PE',
            profile: 'client',
            document: '  '),
        'Passw0rd!');
    expectTarget('SignUp');
    final b = adapter.bodies.last;
    expect(b['ClientId'], 'client123');
    expect(b['Username'], 'ana@x.com');
    expect(b['Password'], 'Passw0rd!');
    final attrs = (b['UserAttributes'] as List).cast<Map>();
    final names = attrs.map((a) => a['Name']).toList();
    expect(names, [
      'name',
      'email',
      'phone_number',
      'custom:country',
      'custom:profile'
    ]);
    expect(res.userConfirmed, isFalse);
    expect(res.userSub, 'sub-1');
  });

  test('signUp includes document when provided', () async {
    adapter.replyJson({'UserConfirmed': true});
    final res = await client.signUp(
        const SignUpData(
            fullName: 'A',
            email: 'a@x.com',
            phone: '+1',
            country: 'PE',
            profile: 'vendor',
            document: 'DNI123'),
        'pw');
    final attrs = (adapter.bodies.last['UserAttributes'] as List).cast<Map>();
    expect(attrs.any((a) => a['Name'] == 'custom:document' && a['Value'] == 'DNI123'),
        isTrue);
    expect(res.userConfirmed, isTrue);
    expect(res.userSub, isNull);
  });

  test('confirmSignUp sends code (Req 5.4)', () async {
    adapter.replyJson({});
    await client.confirmSignUp('ana@x.com', '123456');
    expectTarget('ConfirmSignUp');
    expect(adapter.bodies.last, {
      'ClientId': 'client123',
      'Username': 'ana@x.com',
      'ConfirmationCode': '123456',
    });
  });

  test('signIn sends USER_PASSWORD_AUTH and parses session (Req 5.6)',
      () async {
    adapter.replyJson({
      'AuthenticationResult': {
        'IdToken': 'id',
        'AccessToken': 'acc',
        'RefreshToken': 'ref',
        'ExpiresIn': 600,
      }
    });
    final s = await client.signIn('ana@x.com', 'pw');
    expectTarget('InitiateAuth');
    expect(adapter.bodies.last, {
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'ClientId': 'client123',
      'AuthParameters': {'USERNAME': 'ana@x.com', 'PASSWORD': 'pw'},
    });
    expect(s.idToken, 'id');
    expect(s.accessToken, 'acc');
    expect(s.refreshToken, 'ref');
    expect(s.expiresAt, fixedNow.add(const Duration(seconds: 600)));
  });

  for (final type in ['NotAuthorizedException', 'UserNotFoundException']) {
    test('signIn maps $type to generic message (Req 5.6)', () async {
      adapter.replyJson({'__type': type, 'message': 'Specific detail'},
          status: 400);
      await expectLater(
        client.signIn('ana@x.com', 'bad'),
        throwsA(isA<CognitoException>()
            .having((e) => e.type, 'type', 'NotAuthorizedException')
            .having((e) => e.message, 'message',
                CognitoClient.genericSignInMessage)),
      );
    });
  }

  test('signIn keeps UserNotConfirmedException distinct, strips # prefix',
      () async {
    adapter.replyJson({
      '__type': 'com.amazon#UserNotConfirmedException',
      'message': 'not confirmed'
    }, status: 400);
    await expectLater(
      client.signIn('ana@x.com', 'pw'),
      throwsA(isA<CognitoException>()
          .having((e) => e.isUserNotConfirmed, 'isUserNotConfirmed', isTrue)),
    );
  });

  test('signIn without tokens fails with generic message', () async {
    adapter.replyJson({'ChallengeName': 'SMS_MFA'});
    await expectLater(
      client.signIn('ana@x.com', 'pw'),
      throwsA(isA<CognitoException>().having(
          (e) => e.message, 'message', CognitoClient.genericSignInMessage)),
    );
  });

  test('refresh sends REFRESH_TOKEN_AUTH and keeps refresh token (Req 4.3)',
      () async {
    adapter.replyJson({
      'AuthenticationResult': {
        'IdToken': 'id2',
        'AccessToken': 'acc2',
        'ExpiresIn': 300,
      }
    });
    final s = await client.refresh('ref-old');
    expectTarget('InitiateAuth');
    expect(adapter.bodies.last, {
      'AuthFlow': 'REFRESH_TOKEN_AUTH',
      'ClientId': 'client123',
      'AuthParameters': {'REFRESH_TOKEN': 'ref-old'},
    });
    expect(s.idToken, 'id2');
    expect(s.accessToken, 'acc2');
    expect(s.refreshToken, 'ref-old');
    expect(s.expiresAt, fixedNow.add(const Duration(seconds: 300)));
  });

  test('refresh error is propagated with Cognito type', () async {
    adapter.replyJson(
        {'__type': 'NotAuthorizedException', 'message': 'Refresh Token expired'},
        status: 400);
    await expectLater(
      client.refresh('ref-old'),
      throwsA(isA<CognitoException>()
          .having((e) => e.type, 'type', 'NotAuthorizedException')),
    );
  });

  test('forgotPassword and confirmForgotPassword (Req 5.9)', () async {
    adapter.replyJson({'CodeDeliveryDetails': {}});
    await client.forgotPassword('ana@x.com');
    expectTarget('ForgotPassword');
    expect(adapter.bodies.last,
        {'ClientId': 'client123', 'Username': 'ana@x.com'});

    adapter.replyJson({});
    await client.confirmForgotPassword('ana@x.com', '654321', 'NewPw0rd!');
    expectTarget('ConfirmForgotPassword');
    expect(adapter.bodies.last, {
      'ClientId': 'client123',
      'Username': 'ana@x.com',
      'ConfirmationCode': '654321',
      'Password': 'NewPw0rd!',
    });
  });

  test('confirmForgotPassword surfaces CodeMismatchException', () async {
    adapter.replyJson(
        {'__type': 'CodeMismatchException', 'message': 'Invalid code'},
        status: 400);
    await expectLater(
      client.confirmForgotPassword('a@x.com', '000000', 'pw'),
      throwsA(isA<CognitoException>()
          .having((e) => e.type, 'type', 'CodeMismatchException')
          .having((e) => e.message, 'message', 'Invalid code')),
    );
  });

  test('connection failure maps to network error', () async {
    adapter.replyNetworkError();
    await expectLater(
      client.forgotPassword('a@x.com'),
      throwsA(isA<CognitoException>()
          .having((e) => e.isNetwork, 'isNetwork', isTrue)),
    );
  });
}
