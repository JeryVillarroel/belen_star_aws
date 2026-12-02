import 'package:equatable/equatable.dart';

/// Generic user-facing messages. They never contain response bodies (Req 4.9).
const String kGenericServerMessage =
    'Something went wrong on our side. Please try again later.';
const String kTimeoutMessage = 'The request took too long. Please retry.';
const String kNetworkMessage =
    'Could not connect. Check your connection and retry.';
const String kUnknownMessage = 'Something went wrong. Please try again.';

/// Typed result of mapping an HTTP, timeout, or connection error.
///
/// Dedicated kinds exist for each API code the Client reacts to
/// (Req 4.5 to 4.9, 6.7 to 6.12, 10.13, 15.5, 15.6, 16.4).
sealed class Failure extends Equatable implements Exception {
  const Failure({this.status, this.code, required this.message});

  final int? status;
  final String? code;
  final String message;

  @override
  List<Object?> get props => <Object?>[runtimeType, status, code, message];

  @override
  String toString() => '$runtimeType($status, $code)';
}

/// HTTP 400 with per-field messages (Req 4.5).
final class ValidationFailure extends Failure {
  const ValidationFailure({
    super.status = 400,
    super.code,
    required super.message,
    this.fieldErrors = const <String, String>{},
  });

  final Map<String, String> fieldErrors;

  @override
  List<Object?> get props => <Object?>[...super.props, fieldErrors];
}

/// HTTP 401: the Session is no longer valid (Req 4.3, 4.4).
final class SessionExpiredFailure extends Failure {
  const SessionExpiredFailure({
    super.status = 401,
    super.code,
    required super.message,
  });
}

/// HTTP 403 without a dedicated code.
final class ForbiddenFailure extends Failure {
  const ForbiddenFailure({
    super.status = 403,
    super.code,
    required super.message,
  });
}

/// 403 `WHATSAPP_NOT_VERIFIED` (Req 4.6).
final class WhatsappNotVerifiedFailure extends Failure {
  const WhatsappNotVerifiedFailure({
    super.status = 403,
    super.code = 'WHATSAPP_NOT_VERIFIED',
    required super.message,
  });
}

/// 403 `USER_DISABLED` (Req 4.7).
final class UserDisabledFailure extends Failure {
  const UserDisabledFailure({
    super.status = 403,
    super.code = 'USER_DISABLED',
    required super.message,
  });
}

/// 404 on a resource, or 403 on a case the user may not see.
final class NotAvailableFailure extends Failure {
  const NotAvailableFailure({
    super.status = 404,
    super.code,
    required super.message,
  });
}

/// HTTP 409 (Req 11, 14.10).
final class ConflictFailure extends Failure {
  const ConflictFailure({
    super.status = 409,
    super.code,
    required super.message,
  });
}

/// `CODE_INCORRECT` with the remaining attempts when the API sends them (Req 6.7).
final class CodeIncorrectFailure extends Failure {
  const CodeIncorrectFailure({
    super.status,
    super.code = 'CODE_INCORRECT',
    required super.message,
    this.remainingAttempts,
  });

  final int? remainingAttempts;

  @override
  List<Object?> get props => <Object?>[...super.props, remainingAttempts];
}

/// `CODE_EXPIRED` (Req 6.8).
final class CodeExpiredFailure extends Failure {
  const CodeExpiredFailure({
    super.status,
    super.code = 'CODE_EXPIRED',
    required super.message,
  });
}

/// `CODE_NOT_FOUND` (Req 6.8).
final class CodeNotFoundFailure extends Failure {
  const CodeNotFoundFailure({
    super.status,
    super.code = 'CODE_NOT_FOUND',
    required super.message,
  });
}

/// `CODE_ATTEMPTS_EXCEEDED` (Req 6.8).
final class CodeAttemptsExceededFailure extends Failure {
  const CodeAttemptsExceededFailure({
    super.status,
    super.code = 'CODE_ATTEMPTS_EXCEEDED',
    required super.message,
  });
}

/// `RESEND_TOO_SOON` or `CODE_REQUEST_LIMIT_EXCEEDED` with seconds to wait (Req 6.9).
final class RateLimitedFailure extends Failure {
  const RateLimitedFailure({
    super.status,
    required super.code,
    required super.message,
    this.retryAfterSeconds,
  });

  final int? retryAfterSeconds;

  @override
  List<Object?> get props => <Object?>[...super.props, retryAfterSeconds];
}

/// `WHATSAPP_NUMBER_INVALID` (Req 6.10).
final class WhatsappNumberInvalidFailure extends Failure {
  const WhatsappNumberInvalidFailure({
    super.status,
    super.code = 'WHATSAPP_NUMBER_INVALID',
    required super.message,
  });
}

/// `PHONE_ALREADY_VERIFIED` (Req 6.11).
final class PhoneAlreadyVerifiedFailure extends Failure {
  const PhoneAlreadyVerifiedFailure({
    super.status,
    super.code = 'PHONE_ALREADY_VERIFIED',
    required super.message,
  });
}

/// `ALREADY_VERIFIED` (Req 6.12).
final class AlreadyVerifiedFailure extends Failure {
  const AlreadyVerifiedFailure({
    super.status,
    super.code = 'ALREADY_VERIFIED',
    required super.message,
  });
}

/// `CASE_TOKEN_REQUIRED` (Req 10.13).
final class CaseTokenRequiredFailure extends Failure {
  const CaseTokenRequiredFailure({
    super.status,
    super.code = 'CASE_TOKEN_REQUIRED',
    required super.message,
  });
}

/// `CASE_TOKEN_INVALID` (Req 10.13).
final class CaseTokenInvalidFailure extends Failure {
  const CaseTokenInvalidFailure({
    super.status,
    super.code = 'CASE_TOKEN_INVALID',
    required super.message,
  });
}

/// `CANNOT_DISABLE_SELF` (Req 15.5).
final class CannotDisableSelfFailure extends Failure {
  const CannotDisableSelfFailure({
    super.status,
    super.code = 'CANNOT_DISABLE_SELF',
    required super.message,
  });
}

/// `LAST_ADMIN` (Req 15.5).
final class LastAdminFailure extends Failure {
  const LastAdminFailure({
    super.status,
    super.code = 'LAST_ADMIN',
    required super.message,
  });
}

/// 503 `SYNC_DISABLED`: Oracle sync is turned off (Req 7.5).
final class SyncDisabledFailure extends Failure {
  const SyncDisabledFailure({
    super.status = 503,
    super.code = 'SYNC_DISABLED',
    required super.message,
  });
}

/// 503 `ORACLE_UNAVAILABLE`: the API could not connect to Oracle (Req 7.5).
final class OracleUnavailableFailure extends Failure {
  const OracleUnavailableFailure({
    super.status = 503,
    super.code = 'ORACLE_UNAVAILABLE',
    required super.message,
  });
}

/// 502 `ORACLE_QUERY_FAILED`: a query failed after connecting (Req 7.5).
final class OracleQueryFailedFailure extends Failure {
  const OracleQueryFailedFailure({
    super.status = 502,
    super.code = 'ORACLE_QUERY_FAILED',
    required super.message,
  });
}

/// 504 `ORACLE_TIMEOUT`: the Oracle query exceeded 20 s (Req 7.5).
final class OracleTimeoutFailure extends Failure {
  const OracleTimeoutFailure({
    super.status = 504,
    super.code = 'ORACLE_TIMEOUT',
    required super.message,
  });
}

/// The request did not finish within 30 s (Req 4.8).
final class TimeoutFailure extends Failure {
  const TimeoutFailure({
    super.status,
    super.code,
    super.message = kTimeoutMessage,
  });
}

/// The connection failed (Req 4.8).
final class NetworkFailure extends Failure {
  const NetworkFailure({
    super.status,
    super.code,
    super.message = kNetworkMessage,
  });
}

/// HTTP 5xx. The message is generic; [step] is set only for 502 (Req 4.9).
final class ServerFailure extends Failure {
  const ServerFailure({
    super.status,
    super.code,
    super.message = kGenericServerMessage,
    this.step,
  });

  final String? step;

  @override
  List<Object?> get props => <Object?>[...super.props, step];
}

/// Anything else.
final class UnknownFailure extends Failure {
  const UnknownFailure({
    super.status,
    super.code,
    super.message = kUnknownMessage,
  });
}
