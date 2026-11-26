import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/ordering.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';

/// Data sent to `POST /cases/{caseId}/sightings` (Req 13.5).
class SightingSubmission {
  const SightingSubmission({
    required this.lat,
    required this.lon,
    required this.description,
    required this.reporterEmail,
    required this.reporterPhone,
    required this.mediaKeys,
    this.address,
    this.seenAt,
    this.reporterName,
  });

  final double lat;
  final double lon;
  final String? address;
  final String description;
  final DateTime? seenAt;
  final String reporterEmail;
  final String reporterPhone;
  final String? reporterName;
  final List<String> mediaKeys;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'location': compact(<String, dynamic>{
          'lat': lat,
          'lon': lon,
          'address': address,
        }),
        'description': description,
        if (seenAt != null) 'seenAt': seenAt!.toUtc().toIso8601String(),
        'reporter': compact(<String, dynamic>{
          'email': reporterEmail,
          'phone': reporterPhone,
          'name': reporterName,
        }),
        'mediaKeys': mediaKeys,
      };
}

/// Sighting calls. Methods throw a `Failure` on error.
abstract class SightingsRepository {
  /// Creates a sighting and returns its `sightingId`.
  Future<String> create(String caseId, SightingSubmission submission);

  /// Lists sightings of a case, newest first (Req 13.7).
  Future<List<Sighting>> list(String caseId);
}

class ApiSightingsRepository implements SightingsRepository {
  ApiSightingsRepository(this._api);

  final ApiClient _api;

  @override
  Future<String> create(String caseId, SightingSubmission submission) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.createSighting,
      pathParams: <String, String>{'caseId': caseId},
      data: submission.toJson(),
    );
    return str(asMap(res.data)['sightingId']);
  }

  @override
  Future<List<Sighting>> list(String caseId) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.listSightings,
      pathParams: <String, String>{'caseId': caseId},
    );
    return sortSightingsNewestFirst(<Sighting>[
      for (final m in mapList(asMap(res.data)['items'])) Sighting.fromJson(m),
    ]);
  }
}
