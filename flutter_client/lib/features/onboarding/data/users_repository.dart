import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';

/// Result of `POST /users/me/whatsapp/code` (Req 6.3).
class CodeIssue extends Equatable {
  const CodeIssue({required this.expiresAt, required this.resendAvailableAt});

  factory CodeIssue.fromJson(Map<String, dynamic> json) => CodeIssue(
        expiresAt: dateOr(json['expiresAt']),
        resendAvailableAt: dateOr(json['resendAvailableAt']),
      );

  final DateTime expiresAt;
  final DateTime resendAvailableAt;

  @override
  List<Object?> get props => [expiresAt, resendAvailableAt];
}

/// Onboarding routes (`/users/me` and the WhatsApp verification routes).
/// Every method throws a `Failure` on error.
abstract class UsersRepository {
  Future<UserProfile> getMe();

  /// `PUT /users/me` with only the changed fields (Req 7.2).
  Future<UserProfile> updateMe(Map<String, dynamic> changes);

  Future<CodeIssue> requestWhatsappCode();

  /// Verifies the 6-digit [code]; succeeds with HTTP 200.
  Future<void> verifyWhatsappCode(String code);
}

class ApiUsersRepository implements UsersRepository {
  ApiUsersRepository(this._api);

  final ApiClient _api;

  @override
  Future<UserProfile> getMe() async {
    final res = await _api.call<dynamic>(ApiRoutes.getMe);
    return UserProfile.fromJson(asMap(res.data));
  }

  @override
  Future<UserProfile> updateMe(Map<String, dynamic> changes) async {
    final res = await _api.call<dynamic>(ApiRoutes.updateMe, data: changes);
    return UserProfile.fromJson(asMap(res.data));
  }

  @override
  Future<CodeIssue> requestWhatsappCode() async {
    final res = await _api.call<dynamic>(ApiRoutes.whatsappCode);
    return CodeIssue.fromJson(asMap(res.data));
  }

  @override
  Future<void> verifyWhatsappCode(String code) async {
    await _api.call<dynamic>(ApiRoutes.whatsappVerify,
        data: <String, dynamic>{'code': code});
  }
}
