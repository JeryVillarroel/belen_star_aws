import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/util/query_builders.dart';

/// Reads the public case list. `GET /public/cases` is the only route without
/// the Authorization header (Req 4.2, 8.2).
abstract class PortalRepository {
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country});
}

class ApiPortalRepository implements PortalRepository {
  ApiPortalRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.publicCases,
      query: buildPortalQuery(lat: lat, lon: lon, limit: limit, country: country),
    );
    final Object? body = res.data;
    final Object? list = body is List ? body : asMap(body)['items'] ?? asMap(body)['cases'];
    return mapList(list).map(PublicCase.fromJson).toList(growable: false);
  }
}
