import 'dart:convert';

import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/config/app_config.dart';
import 'package:dio/dio.dart';

/// Error returned by Cognito or the connection to it.
class CognitoException implements Exception {
  const CognitoException(this.type, this.message, {this.isNetwork = false});

  /// Cognito error type, e.g. `UserNotConfirmedException`, or `Network`.
  final String type;
  final String message;
  final bool isNetwork;

  bool get isUserNotConfirmed => type == 'UserNotConfirmedException';

  @override
  String toString() => 'CognitoException($type)';
}

/// Attributes for [CognitoClient.signUp].
class SignUpData {
  const SignUpData({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.country,
    required this.profile,
    this.document,
  });

  final String fullName;
  final String email;
  final String phone;
  final String country;
  final String profile;
  final String? document;
}

/// Result of sign-up.
class SignUpResult {
  const SignUpResult({required this.userConfirmed, this.userSub});
  final bool userConfirmed;
  final String? userSub;
}

/// Thin Cognito IDP JSON client over Dio (no client secret, Req 1.6).
/// Use a Dio without the auth/refresh interceptors.
class CognitoClient {
  CognitoClient(
    this._dio, {
    String? clientId,
    String? endpoint,
    DateTime Function()? now,
  })  : _clientId = clientId ?? AppConfig.cognitoClientId,
        _endpoint = endpoint ?? AppConfig.cognitoEndpoint,
        _now = now ?? DateTime.now;

  final Dio _dio;
  final String _clientId;
  final String _endpoint;
  final DateTime Function() _now;

  static const String _targetPrefix = 'AWSCognitoIdentityProviderService.';

  /// Message that does not reveal whether the email exists (Req 5.8).
  static const String genericSignInMessage = 'Incorrect email or password.';

  /// Attribute list for sign-up; optional document omitted when empty (Req 5.3).
  static List<Map<String, String>> signUpAttributes(SignUpData d) {
    final doc = d.document?.trim() ?? '';
    return <Map<String, String>>[
      {'Name': 'name', 'Value': d.fullName},
      {'Name': 'email', 'Value': d.email},
      {'Name': 'phone_number', 'Value': d.phone},
      {'Name': 'custom:country', 'Value': d.country},
      {'Name': 'custom:profile', 'Value': d.profile},
      if (doc.isNotEmpty) {'Name': 'custom:document', 'Value': doc},
    ];
  }

  Future<SignUpResult> signUp(SignUpData data, String password) async {
    final r = await _call('SignUp', {
      'ClientId': _clientId,
      'Username': data.email,
      'Password': password,
      'UserAttributes': signUpAttributes(data),
    });
    return SignUpResult(
      userConfirmed: r['UserConfirmed'] == true,
      userSub: r['UserSub'] is String ? r['UserSub'] as String : null,
    );
  }

  Future<void> confirmSignUp(String email, String code) =>
      _call('ConfirmSignUp', {
        'ClientId': _clientId,
        'Username': email,
        'ConfirmationCode': code,
      });

  Future<void> resendConfirmation(String email) =>
      _call('ResendConfirmationCode', {
        'ClientId': _clientId,
        'Username': email,
      });

  /// `InitiateAuth` with `USER_PASSWORD_AUTH`. The password is only sent to Cognito.
  Future<Session> signIn(String email, String password) async {
    final Map<String, dynamic> r;
    try {
      r = await _call('InitiateAuth', {
        'AuthFlow': 'USER_PASSWORD_AUTH',
        'ClientId': _clientId,
        'AuthParameters': {'USERNAME': email, 'PASSWORD': password},
      });
    } on CognitoException catch (e) {
      if (e.type == 'NotAuthorizedException' ||
          e.type == 'UserNotFoundException') {
        throw const CognitoException(
            'NotAuthorizedException', genericSignInMessage);
      }
      rethrow;
    }
    final auth = r['AuthenticationResult'];
    if (auth is! Map ||
        auth['IdToken'] is! String ||
        auth['AccessToken'] is! String ||
        auth['RefreshToken'] is! String) {
      throw const CognitoException(
          'UnsupportedChallenge', genericSignInMessage);
    }
    return Session(
      idToken: auth['IdToken'] as String,
      accessToken: auth['AccessToken'] as String,
      refreshToken: auth['RefreshToken'] as String,
      expiresAt: _expiry(auth['ExpiresIn']),
    );
  }

  /// `REFRESH_TOKEN_AUTH`. Cognito does not return a new refresh token, so
  /// the current one is kept.
  Future<Session> refresh(String refreshToken) async {
    final r = await _call('InitiateAuth', {
      'AuthFlow': 'REFRESH_TOKEN_AUTH',
      'ClientId': _clientId,
      'AuthParameters': {'REFRESH_TOKEN': refreshToken},
    });
    final auth = r['AuthenticationResult'];
    if (auth is! Map || auth['IdToken'] is! String) {
      throw const CognitoException(
          'NotAuthorizedException', 'Session could not be refreshed.');
    }
    return Session(
      idToken: auth['IdToken'] as String,
      accessToken: auth['AccessToken'] is String
          ? auth['AccessToken'] as String
          : '',
      refreshToken: auth['RefreshToken'] is String
          ? auth['RefreshToken'] as String
          : refreshToken,
      expiresAt: _expiry(auth['ExpiresIn']),
    );
  }

  Future<void> forgotPassword(String email) => _call('ForgotPassword', {
        'ClientId': _clientId,
        'Username': email,
      });

  Future<void> confirmForgotPassword(
          String email, String code, String newPassword) =>
      _call('ConfirmForgotPassword', {
        'ClientId': _clientId,
        'Username': email,
        'ConfirmationCode': code,
        'Password': newPassword,
      });

  DateTime _expiry(Object? expiresIn) {
    final secs = expiresIn is num ? expiresIn.toInt() : 3600;
    return _now().toUtc().add(Duration(seconds: secs));
  }

  /// Dio only auto-decodes `application/json`; Cognito replies with
  /// `application/x-amz-json-1.1`, so String bodies are decoded here.
  static Object? _decode(Object? data) {
    if (data is String && data.isNotEmpty) {
      try {
        return jsonDecode(data);
      } on FormatException {
        return null;
      }
    }
    return data;
  }

  Future<Map<String, dynamic>> _call(
      String op, Map<String, dynamic> body) async {
    try {
      final res = await _dio.post<dynamic>(
        _endpoint,
        // Dio only JSON-encodes Maps for application/json; x-amz-json-1.1 would be form-encoded.
        data: jsonEncode(body),
        options: Options(
          headers: {
            'X-Amz-Target': '$_targetPrefix$op',
            'Content-Type': 'application/x-amz-json-1.1',
          },
          contentType: 'application/x-amz-json-1.1',
          responseType: ResponseType.json,
        ),
      );
      final d = _decode(res.data);
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on DioException catch (e) {
      final data = _decode(e.response?.data);
      if (data is Map) {
        var type = (data['__type'] ?? data['code'] ?? 'Unknown').toString();
        final hash = type.lastIndexOf('#');
        if (hash >= 0) type = type.substring(hash + 1);
        final msg = (data['message'] ?? data['Message'] ?? 'Request failed.')
            .toString();
        throw CognitoException(type, msg);
      }
      throw const CognitoException(
          'Network', 'Could not connect. Check your connection and retry.',
          isNetwork: true);
    }
  }
}
