import 'dart:convert';

import 'package:belen_star/core/network/failure.dart';

/// Maps an HTTP status, response body, and timeout or connection condition to
/// a [Failure]. Total: never throws and tolerates any body shape
/// (Req 4.5 to 4.9).
///
/// [body] may be a decoded JSON value, a JSON string, plain text, or null.
Failure mapFailure(
  int? status,
  Object? body, {
  bool isTimeout = false,
  bool isConnection = false,
}) {
  try {
    return _map(status, body, isTimeout, isConnection);
  } catch (_) {
    return UnknownFailure(status: status);
  }
}

Failure _map(int? status, Object? rawBody, bool isTimeout, bool isConnection) {
  if (isTimeout) return TimeoutFailure(status: status);
  if (isConnection) return NetworkFailure(status: status);

  final Map<String, dynamic> body = _asMap(rawBody);
  final String? code = _str(body['code']);
  final String? envelopeMessage = _str(body['error']) ?? _str(body['message']);

  // Sync monitor codes arrive on 5xx statuses, so they are matched before the
  // generic 5xx branch. Messages are fixed; the body is never exposed (Req 4.9).
  switch (code) {
    case 'SYNC_DISABLED':
      return SyncDisabledFailure(
        status: status,
        message: 'Oracle sync is disabled.',
      );
    case 'ORACLE_UNAVAILABLE':
      return OracleUnavailableFailure(
        status: status,
        message: 'Oracle is unavailable.',
      );
    case 'ORACLE_QUERY_FAILED':
      return OracleQueryFailedFailure(
        status: status,
        message: 'The Oracle query failed.',
      );
    case 'ORACLE_TIMEOUT':
      return OracleTimeoutFailure(
        status: status,
        message: 'The Oracle query timed out.',
      );
  }

  // 500 and 502 never expose the body; only 502 exposes `step` (Req 4.9).
  if (status != null && status >= 500 && status <= 599) {
    return ServerFailure(
      status: status,
      step: status == 502 ? _str(body['step']) : null,
    );
  }

  String msg(String fallback) => envelopeMessage ?? fallback;

  switch (code) {
    case 'WHATSAPP_NOT_VERIFIED':
      return WhatsappNotVerifiedFailure(
        status: status,
        message: msg('WhatsApp number not verified.'),
      );
    case 'USER_DISABLED':
      return UserDisabledFailure(
        status: status,
        message: msg('Account disabled.'),
      );
    case 'CODE_INCORRECT':
      return CodeIncorrectFailure(
        status: status,
        message: msg('Incorrect code.'),
        remainingAttempts: _int(body, const <String>[
          'remainingAttempts',
          'attemptsRemaining',
          'remaining_attempts',
          'remaining',
        ]),
      );
    case 'CODE_EXPIRED':
      return CodeExpiredFailure(status: status, message: msg('Code expired.'));
    case 'CODE_NOT_FOUND':
      return CodeNotFoundFailure(
        status: status,
        message: msg('Code not found.'),
      );
    case 'CODE_ATTEMPTS_EXCEEDED':
      return CodeAttemptsExceededFailure(
        status: status,
        message: msg('Too many attempts.'),
      );
    case 'RESEND_TOO_SOON':
    case 'CODE_REQUEST_LIMIT_EXCEEDED':
      return RateLimitedFailure(
        status: status,
        code: code!,
        message: msg('Please wait before requesting a new code.'),
        retryAfterSeconds: _int(body, const <String>[
          'retryAfterSeconds',
          'retryAfter',
          'retry_after_seconds',
          'secondsToWait',
          'waitSeconds',
          'seconds',
        ]),
      );
    case 'WHATSAPP_NUMBER_INVALID':
      return WhatsappNumberInvalidFailure(
        status: status,
        message: msg('Invalid WhatsApp number.'),
      );
    case 'PHONE_ALREADY_VERIFIED':
      return PhoneAlreadyVerifiedFailure(
        status: status,
        message: msg('Phone already verified by another user.'),
      );
    case 'ALREADY_VERIFIED':
      return AlreadyVerifiedFailure(
        status: status,
        message: msg('Already verified.'),
      );
    case 'CASE_TOKEN_REQUIRED':
      return CaseTokenRequiredFailure(
        status: status,
        message: msg('Case token required.'),
      );
    case 'CASE_TOKEN_INVALID':
      return CaseTokenInvalidFailure(
        status: status,
        message: msg('Case token invalid.'),
      );
    case 'CANNOT_DISABLE_SELF':
      return CannotDisableSelfFailure(
        status: status,
        message: msg('You cannot disable yourself.'),
      );
    case 'LAST_ADMIN':
      return LastAdminFailure(
        status: status,
        message: msg('Cannot remove the last administrator.'),
      );
  }

  switch (status) {
    case 400:
      return ValidationFailure(
        code: code,
        message: msg('Invalid request.'),
        fieldErrors: _fieldErrors(body),
      );
    case 401:
      return SessionExpiredFailure(
        code: code,
        message: msg('Session expired.'),
      );
    case 403:
      return ForbiddenFailure(code: code, message: msg('Access denied.'));
    case 404:
      return NotAvailableFailure(code: code, message: msg('Not available.'));
    case 409:
      return ConflictFailure(code: code, message: msg('Conflict.'));
  }
  return UnknownFailure(status: status, code: code);
}

Map<String, dynamic> _asMap(Object? raw) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } catch (_) {
      return const <String, dynamic>{};
    }
  }
  if (value is Map) {
    return <String, dynamic>{
      for (final MapEntry<dynamic, dynamic> e in value.entries)
        e.key.toString(): e.value,
    };
  }
  return const <String, dynamic>{};
}

String? _str(Object? v) {
  if (v is String && v.trim().isNotEmpty) return v;
  return null;
}

int? _int(Map<String, dynamic> body, List<String> keys) {
  for (final String k in keys) {
    final Object? v = body[k];
    if (v is int) return v;
    if (v is num && v.isFinite) return v.toInt();
    if (v is String) {
      final int? p = int.tryParse(v.trim());
      if (p != null) return p;
    }
  }
  return null;
}

/// Reads the errors array. Items may be `{field|path|param, message|error|msg}`
/// objects or plain strings (stored under the key `_`).
Map<String, String> _fieldErrors(Map<String, dynamic> body) {
  final Object? raw =
      body['errors'] ?? body['details'] ?? body['validationErrors'];
  final Map<String, String> out = <String, String>{};
  if (raw is List) {
    for (final Object? item in raw) {
      if (item is Map) {
        final String? field =
            _str(item['field']) ??
            _str(item['path']) ??
            _str(item['param']) ??
            _str(item['name']);
        final String? message =
            _str(item['message']) ?? _str(item['error']) ?? _str(item['msg']);
        if (message != null) out.putIfAbsent(field ?? '_', () => message);
      } else if (item is String && item.trim().isNotEmpty) {
        out.putIfAbsent('_', () => item);
      }
    }
  } else if (raw is Map) {
    for (final MapEntry<dynamic, dynamic> e in raw.entries) {
      final String? m =
          _str(e.value) ??
          (e.value is List && (e.value as List).isNotEmpty
              ? _str((e.value as List).first)
              : null);
      if (m != null) out[e.key.toString()] = m;
    }
  }
  return out;
}
