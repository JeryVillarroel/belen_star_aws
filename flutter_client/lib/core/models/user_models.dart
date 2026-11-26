import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

/// Own profile (`GET /users/me`). Shown only to its owner (Requirement 17.3).
class UserProfile extends Equatable {
  const UserProfile({
    required this.userSub,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.country,
    required this.profile,
    required this.status,
    required this.whatsappVerified,
    this.document,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        userSub: str(json['userSub']),
        fullName: str(json['fullName']),
        email: str(json['email']),
        phone: str(json['phone']),
        country: str(json['country']),
        profile: str(json['profile']),
        status: str(json['status']),
        whatsappVerified: boolOr(json['whatsappVerified']),
        document: strOrNull(json['document']),
      );

  final String userSub;
  final String fullName;
  final String email;
  final String phone;
  final String country;
  final String profile;
  final String status;
  final bool whatsappVerified;
  final String? document;

  Map<String, dynamic> toJson() => compact({
        'userSub': userSub,
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'country': country,
        'profile': profile,
        'status': status,
        'whatsappVerified': whatsappVerified,
        'document': document,
      });

  UserProfile copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? country,
    String? document,
    bool? whatsappVerified,
    String? status,
  }) =>
      UserProfile(
        userSub: userSub,
        fullName: fullName ?? this.fullName,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        country: country ?? this.country,
        profile: profile,
        status: status ?? this.status,
        whatsappVerified: whatsappVerified ?? this.whatsappVerified,
        document: document ?? this.document,
      );

  @override
  List<Object?> get props => [
        userSub,
        fullName,
        email,
        phone,
        country,
        profile,
        status,
        whatsappVerified,
        document,
      ];
}

/// User as listed to an Administrator. It has no `document` field
/// (Requirements 15.11, 17.3): the key is dropped on parse and never emitted.
class AdminUser extends Equatable {
  const AdminUser({
    required this.userSub,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.country,
    required this.profile,
    required this.status,
    required this.whatsappVerified,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        userSub: str(json['userSub']),
        fullName: str(json['fullName']),
        email: str(json['email']),
        phone: str(json['phone']),
        country: str(json['country']),
        profile: str(json['profile']),
        status: str(json['status']),
        whatsappVerified: boolOr(json['whatsappVerified']),
      );

  final String userSub;
  final String fullName;
  final String email;
  final String phone;
  final String country;
  final String profile;
  final String status;
  final bool whatsappVerified;

  Map<String, dynamic> toJson() => {
        'userSub': userSub,
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'country': country,
        'profile': profile,
        'status': status,
        'whatsappVerified': whatsappVerified,
      };

  AdminUser copyWith({String? status}) => AdminUser(
        userSub: userSub,
        fullName: fullName,
        email: email,
        phone: phone,
        country: country,
        profile: profile,
        status: status ?? this.status,
        whatsappVerified: whatsappVerified,
      );

  @override
  List<Object?> get props => [
        userSub,
        fullName,
        email,
        phone,
        country,
        profile,
        status,
        whatsappVerified,
      ];
}

/// Case_Token returned by `POST /cases/verification/confirm`.
/// Kept in memory only (Requirement 10.16): it must never be written to storage.
class CaseToken extends Equatable {
  const CaseToken({required this.value, required this.expiresAt});

  factory CaseToken.fromJson(Map<String, dynamic> json) => CaseToken(
        value: str(json['caseToken']),
        expiresAt: dateOr(json['expiresAt']),
      );

  final String value;
  final DateTime expiresAt;

  Map<String, dynamic> toJson() => {
        'caseToken': value,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
      };

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  @override
  List<Object?> get props => [value, expiresAt];

  /// Never prints the token (Requirement 4.10).
  @override
  String toString() => 'CaseToken(expiresAt: $expiresAt)';
}
