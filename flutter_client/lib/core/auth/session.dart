import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

/// Cognito tokens kept in browser storage (Requirement 17.2).
/// No password, Verification_Code or Case_Token is part of it.
class Session extends Equatable {
  const Session({
    required this.idToken,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  factory Session.fromJson(Map<String, dynamic> json) => Session(
        idToken: str(json['idToken']),
        accessToken: str(json['accessToken']),
        refreshToken: str(json['refreshToken']),
        expiresAt: dateOr(json['expiresAt']),
      );

  final String idToken;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  Map<String, dynamic> toJson() => {
        'idToken': idToken,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
      };

  Session copyWith({
    String? idToken,
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
  }) =>
      Session(
        idToken: idToken ?? this.idToken,
        accessToken: accessToken ?? this.accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
        expiresAt: expiresAt ?? this.expiresAt,
      );

  @override
  List<Object?> get props => [idToken, accessToken, refreshToken, expiresAt];

  /// Never prints tokens (Requirement 4.10).
  @override
  String toString() => 'Session(expiresAt: $expiresAt)';
}
