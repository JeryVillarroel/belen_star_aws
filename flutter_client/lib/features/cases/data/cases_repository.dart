import 'package:belen_star/core/domain/reducers.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/ordering.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/util/query_builders.dart';

/// Case list, detail, history, edit, and status calls (Req 9, 11).
/// Every method throws a `Failure` on error.
abstract class CasesRepository {
  Future<List<CaseRecord>> list({String? status, int limit = 50});
  Future<CaseRecord> get(String caseId);

  /// History entries in ascending timestamp order (Req 9.5).
  Future<List<HistoryEntry>> history(String caseId);

  /// Sends the Case_Data keys only (Req 11.2).
  Future<CaseRecord> update(String caseId, CaseData data);
  Future<CaseRecord> changeStatus(String caseId, String status, String note);
}

class ApiCasesRepository implements CasesRepository {
  ApiCasesRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<CaseRecord>> list({
    String? status,
    int limit = 50,
  }) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.listCases,
      query: buildCaseListQuery(status: status, limit: limit),
    );
    return [
      for (final m in mapList(asMap(res.data)['items'])) CaseRecord.fromJson(m),
    ];
  }

  @override
  Future<CaseRecord> get(String caseId) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.getCase,
      pathParams: {'caseId': caseId},
    );
    return CaseRecord.fromJson(asMap(res.data));
  }

  @override
  Future<List<HistoryEntry>> history(String caseId) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.caseHistory,
      pathParams: {'caseId': caseId},
    );
    return sortHistoryAscending([
      for (final m in mapList(asMap(res.data)['history']))
        HistoryEntry.fromJson(m),
    ]);
  }

  @override
  Future<CaseRecord> update(String caseId, CaseData data) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.updateCase,
      pathParams: {'caseId': caseId},
      data: caseEditPayload(data.toJson()),
    );
    return CaseRecord.fromJson(asMap(res.data));
  }

  @override
  Future<CaseRecord> changeStatus(
      String caseId, String status, String note) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.updateCaseStatus,
      pathParams: {'caseId': caseId},
      data: {'status': status, if (note.isNotEmpty) 'note': note},
    );
    return CaseRecord.fromJson(asMap(res.data));
  }
}
