import 'dart:convert';

import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/failure_mapper.dart';
import 'package:glados/glados.dart';

const List<String> _codes = <String>[
  'WHATSAPP_NOT_VERIFIED',
  'USER_DISABLED',
  'CODE_INCORRECT',
  'CODE_EXPIRED',
  'CODE_NOT_FOUND',
  'CODE_ATTEMPTS_EXCEEDED',
  'RESEND_TOO_SOON',
  'CODE_REQUEST_LIMIT_EXCEEDED',
  'WHATSAPP_NUMBER_INVALID',
  'PHONE_ALREADY_VERIFIED',
  'ALREADY_VERIFIED',
  'CASE_TOKEN_REQUIRED',
  'CASE_TOKEN_INVALID',
  'CANNOT_DISABLE_SELF',
  'LAST_ADMIN',
];

Type _typeForCode(String code) => switch (code) {
      'WHATSAPP_NOT_VERIFIED' => WhatsappNotVerifiedFailure,
      'USER_DISABLED' => UserDisabledFailure,
      'CODE_INCORRECT' => CodeIncorrectFailure,
      'CODE_EXPIRED' => CodeExpiredFailure,
      'CODE_NOT_FOUND' => CodeNotFoundFailure,
      'CODE_ATTEMPTS_EXCEEDED' => CodeAttemptsExceededFailure,
      'RESEND_TOO_SOON' || 'CODE_REQUEST_LIMIT_EXCEEDED' => RateLimitedFailure,
      'WHATSAPP_NUMBER_INVALID' => WhatsappNumberInvalidFailure,
      'PHONE_ALREADY_VERIFIED' => PhoneAlreadyVerifiedFailure,
      'ALREADY_VERIFIED' => AlreadyVerifiedFailure,
      'CASE_TOKEN_REQUIRED' => CaseTokenRequiredFailure,
      'CASE_TOKEN_INVALID' => CaseTokenInvalidFailure,
      'CANNOT_DISABLE_SELF' => CannotDisableSelfFailure,
      _ => LastAdminFailure,
    };

/// Builds an arbitrary body of many shapes from a selector and a text seed.
Object? _body(int kind, String text, {Map<String, Object?>? envelope}) {
  switch (kind % 10) {
    case 0:
      return null;
    case 1:
      return text;
    case 2:
      return 42;
    case 3:
      return <Object?>[text, 1, null];
    case 4:
      return jsonEncode(envelope ?? <String, Object?>{'x': text});
    case 5:
      return <String, Object?>{'code': 5, 'error': <Object?>[], 'errors': text, 'step': 3};
    case 6:
      return <Object?, Object?>{1: text, null: text, 'errors': <Object?>[null, 7, <Object?, Object?>{'field': 1}]};
    case 7:
      return '{"unterminated": ';
    default:
      return envelope ?? <String, Object?>{};
  }
}

void main() {
  // Feature: flutter-web-client, Property 8: Failure mapping is total and classified
  // **Validates: Requirements 4.5, 4.6, 4.7, 4.8, 4.9, 6.7, 6.8, 6.9, 6.10, 6.11, 6.12, 10.13, 15.5, 15.6, 16.4**
  Glados3(any.intInRange(-1, 700), any.intInRange(0, 100), any.letterOrDigits,
          ExploreConfig(numRuns: 300))
      .test('never throws and always returns a Failure for arbitrary input',
          (statusRaw, kind, text) {
    final int? status = statusRaw < 0 ? null : statusRaw;
    for (final bool t in <bool>[false, true]) {
      for (final bool c in <bool>[false, true]) {
        final Failure f =
            mapFailure(status, _body(kind, text), isTimeout: t, isConnection: c);
        expect(f.message.isNotEmpty, isTrue);
      }
    }
  });

  Glados3(any.intInRange(0, 100), any.letterOrDigits, any.intInRange(0, 15),
          ExploreConfig(numRuns: 200))
      .test('timeout and connection conditions map to their own kinds',
          (kind, text, _) {
    expect(mapFailure(null, _body(kind, text), isTimeout: true),
        isA<TimeoutFailure>());
    expect(mapFailure(null, _body(kind, text), isConnection: true),
        isA<NetworkFailure>());
  });

  Glados3(any.intInRange(500, 600), any.letterOrDigits, any.letterOrDigits,
          ExploreConfig(numRuns: 200))
      .test('5xx is generic; step only exposed on 502', (status, step, msg) {
    final Map<String, Object?> env = <String, Object?>{
      'error': 'secret-$msg',
      'message': 'secret-$msg',
      'step': step,
      'code': 'LAST_ADMIN',
    };
    for (final Object? body in <Object?>[env, jsonEncode(env)]) {
      final Failure f = mapFailure(status, body);
      expect(f, isA<ServerFailure>());
      expect(f.message, kGenericServerMessage);
      final String? s = (f as ServerFailure).step;
      if (status == 502) {
        expect(s, step.trim().isEmpty ? isNull : step);
      } else {
        expect(s, isNull);
      }
    }
  });

  Glados3(any.intInRange(0, _codes.length), any.intInRange(100, 500),
          any.letterOrDigits, ExploreConfig(numRuns: 200))
      .test('known API codes map to their dedicated kind (non-5xx)',
          (i, status, msg) {
    final String code = _codes[i];
    final Map<String, Object?> env = <String, Object?>{'code': code, 'error': msg};
    for (final Object? body in <Object?>[env, jsonEncode(env)]) {
      final Failure f = mapFailure(status, body);
      expect(f.runtimeType, _typeForCode(code));
      expect(f.code, code);
      expect(f.status, status);
    }
  });

  Glados2(any.intInRange(0, 100), any.letterOrDigits,
          ExploreConfig(numRuns: 200))
      .test('uncoded 400/401/403/404/409 are classified by status',
          (kind, text) {
    final Map<String, Type> expected = <String, Type>{
      '400': ValidationFailure,
      '401': SessionExpiredFailure,
      '403': ForbiddenFailure,
      '404': NotAvailableFailure,
      '409': ConflictFailure,
    };
    for (final MapEntry<String, Type> e in expected.entries) {
      final Failure f = mapFailure(int.parse(e.key),
          _body(kind, text, envelope: <String, Object?>{'message': text}));
      expect(f.runtimeType, e.value);
    }
    // Other 4xx statuses without a known code fall through to Unknown.
    expect(mapFailure(418, _body(kind, text)), isA<UnknownFailure>());
  });
}
