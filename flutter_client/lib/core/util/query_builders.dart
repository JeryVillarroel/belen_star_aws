// Query builders for the public portal and the case list
// (Req 8.3, 8.4, 8.5, 9.2, 9.3).

const int portalDefaultLimit = 20;
const int portalMinLimit = 1;
const int portalMaxLimit = 50;
const int caseListDefaultLimit = 20;
const int caseListMinLimit = 1;
const int caseListMaxLimit = 100;

/// The four case statuses accepted as a list filter.
const List<String> caseStatusValues = <String>[
  'ACTIVO',
  'EN_INVESTIGACION',
  'ENCONTRADO',
  'CERRADO',
];

int clampLimit(int limit, int min, int max) =>
    limit < min ? min : (limit > max ? max : limit);

/// Public portal query. `lat` and `lon` are included only when both are
/// available and are valid coordinates; `limit` is clamped to 1..50.
/// `country` is included only when non-null and non-empty.
Map<String, String> buildPortalQuery({
  double? lat,
  double? lon,
  int limit = portalDefaultLimit,
  String? country,
}) {
  final Map<String, String> q = <String, String>{
    'limit': clampLimit(limit, portalMinLimit, portalMaxLimit).toString(),
  };
  if (lat != null &&
      lon != null &&
      lat.isFinite &&
      lon.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lon >= -180 &&
      lon <= 180) {
    q['lat'] = lat.toString();
    q['lon'] = lon.toString();
  }
  if (country != null && country.isNotEmpty) {
    q['country'] = country;
  }
  return q;
}

/// Case list query. `status` is included only when it is one of the four
/// statuses; `limit` is clamped to 1..100.
Map<String, String> buildCaseListQuery({
  String? status,
  int limit = caseListDefaultLimit,
}) {
  final Map<String, String> q = <String, String>{
    'limit': clampLimit(limit, caseListMinLimit, caseListMaxLimit).toString(),
  };
  if (status != null && caseStatusValues.contains(status)) {
    q['status'] = status;
  }
  return q;
}
