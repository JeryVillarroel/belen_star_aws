import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';

/// Loads the sightings shown on the Case_Map (Req 9.11).
abstract class CaseMapRepository {
  /// Calls `GET /cases/{caseId}/sightings`. Throws a `Failure` on error;
  /// HTTP 403 is a `ForbiddenFailure` (Req 9.21).
  Future<List<Sighting>> sightings(String caseId);
}

class ApiCaseMapRepository implements CaseMapRepository {
  ApiCaseMapRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<Sighting>> sightings(String caseId) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.listSightings,
      pathParams: {'caseId': caseId},
    );
    final data = res.data;
    final List<Map<String, dynamic>> rows = data is List
        ? mapList(data)
        : (() {
            final m = asMap(data);
            return mapList(m['items'] ?? m['sightings']);
          })();
    return [for (final m in rows) Sighting.fromJson(m)];
  }
}
