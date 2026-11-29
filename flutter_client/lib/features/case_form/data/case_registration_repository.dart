import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';

/// Case registration calls (Req 10.3, 10.4, 10.11). Every method throws a
/// `Failure` on error. The Case_Token is only passed through, never stored.
abstract class CaseRegistrationRepository {
  /// `POST /cases/verification/request`.
  Future<CodeIssue> requestCode();

  /// `POST /cases/verification/confirm`.
  Future<CaseToken> confirmCode(String code);

  /// `POST /cases` with the case data and `caseToken`; returns the new case id.
  Future<String> createCase(CaseData data, String caseToken,
      {String lang = 'es'});
}

class ApiCaseRegistrationRepository implements CaseRegistrationRepository {
  ApiCaseRegistrationRepository(this._api);

  final ApiClient _api;

  @override
  Future<CodeIssue> requestCode() async {
    final res = await _api.call<dynamic>(ApiRoutes.caseVerificationRequest);
    return CodeIssue.fromJson(asMap(res.data));
  }

  @override
  Future<CaseToken> confirmCode(String code) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.caseVerificationConfirm,
      data: <String, dynamic>{'code': code},
    );
    return CaseToken.fromJson(asMap(res.data));
  }

  @override
  Future<String> createCase(CaseData data, String caseToken,
      {String lang = 'es'}) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.createCase,
      data: <String, dynamic>{...data.toJson(), 'caseToken': caseToken,
        'lang': lang == 'en' ? 'en' : 'es',
      },
    );
    final body = asMap(res.data);
    final id = strOrNull(body['caseId']) ?? strOrNull(asMap(body['case'])['caseId']);
    return id ?? '';
  }
}
