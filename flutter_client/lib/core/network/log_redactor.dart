import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const String kRedacted = '[REDACTED]';

final RegExp _jwt = RegExp(r'eyJ[A-Za-z0-9_\-]*(?:\.[A-Za-z0-9_\-]*){1,2}');
final RegExp _bearer = RegExp(
  r'\b(?:Bearer|Basic)\s+\S+',
  caseSensitive: false,
);
final RegExp _sensitiveKeyValue = RegExp(
  r'''(["']?(?:authorization|id_?token|access_?token|refresh_?token|token|case_?token|caseToken|code|verification_?code|password|secret)["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;&}\]]+)''',
  caseSensitive: false,
);
// Opaque tokens such as a Case_Token: long runs of token characters.
final RegExp _opaqueToken = RegExp(r'[A-Za-z0-9_\-.~+/=]{16,}');
// Phone numbers: optional +, then 7 or more digits with optional separators.
final RegExp _phone = RegExp(r'\+?\d(?:[\s\-().]?\d){6,}');
final RegExp _sixDigits = RegExp(r'(?<!\d)\d{6}(?!\d)');

/// Removes tokens, 6-digit codes, Case_Tokens, and phone numbers from [input]
/// (Req 4.10, 17.4). Values in [secrets] are removed verbatim as well.
String redact(String input, {Iterable<String> secrets = const <String>[]}) {
  String out = input;
  for (final String s in secrets) {
    if (s.isNotEmpty) out = out.replaceAll(s, kRedacted);
  }
  out = out.replaceAll(_jwt, kRedacted);
  out = out.replaceAll(_bearer, kRedacted);
  out = out.replaceAllMapped(
    _sensitiveKeyValue,
    (Match m) => '${m[1]}$kRedacted',
  );
  out = out.replaceAll(_opaqueToken, kRedacted);
  out = out.replaceAll(_phone, kRedacted);
  out = out.replaceAll(_sixDigits, kRedacted);
  return out;
}

/// Dio interceptor that logs requests and responses with redaction.
/// Enabled only in debug builds by default (Req 4.10).
class RedactingLogger extends Interceptor {
  RedactingLogger({bool? enabled, void Function(String line)? sink})
    : enabled = enabled ?? kDebugMode,
      _sink = sink ?? debugPrint;

  final bool enabled;
  final void Function(String line) _sink;

  void _log(String line) {
    if (enabled) _sink(redact(line));
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _log('--> ${options.method} ${options.uri}');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _log('<-- ${response.statusCode} ${response.requestOptions.uri}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log(
      '<-- ERROR ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.uri}',
    );
    handler.next(err);
  }
}
