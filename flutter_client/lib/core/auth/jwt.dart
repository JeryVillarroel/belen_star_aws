import 'dart:convert';

import 'package:belen_star/core/domain/profile_group.dart';

/// Unverified JWT claims. The API Gateway authorizer verifies the signature.
class JwtClaims {
  const JwtClaims({this.sub, this.groups = const {}, this.exp});

  static const empty = JwtClaims();

  final String? sub;
  final Set<ProfileGroup> groups;
  final DateTime? exp;
}

class Jwt {
  const Jwt._();

  /// Decodes the payload of [token]. Never throws; malformed tokens yield [JwtClaims.empty].
  static JwtClaims decodeClaims(String? token) {
    try {
      if (token == null) return JwtClaims.empty;
      final parts = token.split('.');
      if (parts.length != 3) return JwtClaims.empty;
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final json = jsonDecode(payload);
      if (json is! Map) return JwtClaims.empty;
      final sub = json['sub'];
      final rawGroups = json['cognito:groups'];
      final exp = json['exp'];
      return JwtClaims(
        sub: sub is String ? sub : null,
        groups: rawGroups is List ? ProfileGroup.parseAll(rawGroups) : const {},
        exp: exp is num
            ? DateTime.fromMillisecondsSinceEpoch(
                exp.toInt() * 1000,
                isUtc: true,
              )
            : null,
      );
    } catch (_) {
      return JwtClaims.empty;
    }
  }

  /// Recognized groups of the token; empty for malformed tokens.
  static Set<ProfileGroup> groupsOf(String? token) =>
      decodeClaims(token).groups;
}
