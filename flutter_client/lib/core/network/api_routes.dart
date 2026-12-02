/// One API route. Mirrors `api_gateway/routes.json` (Req 4.1, 4.2).
class ApiRoute {
  const ApiRoute(this.method, this.path, {this.auth = true});
  final String method;

  /// Path template, e.g. `/cases/{caseId}`.
  final String path;
  final bool auth;

  /// Replaces `{name}` placeholders with URL-encoded values.
  String build([Map<String, String> params = const <String, String>{}]) {
    String out = path;
    params.forEach((String k, String v) {
      out = out.replaceAll('{$k}', Uri.encodeComponent(v));
    });
    return out;
  }
}

/// All 25 routes of the Platform API. Only `GET /public/cases` is public.
class ApiRoutes {
  const ApiRoutes._();

  static const ApiRoute createCase = ApiRoute('POST', '/cases');
  static const ApiRoute listCases = ApiRoute('GET', '/cases');
  static const ApiRoute getCase = ApiRoute('GET', '/cases/{caseId}');
  static const ApiRoute updateCase = ApiRoute('PUT', '/cases/{caseId}');
  static const ApiRoute updateCaseStatus = ApiRoute(
    'PUT',
    '/cases/{caseId}/status',
  );
  static const ApiRoute caseHistory = ApiRoute(
    'GET',
    '/cases/{caseId}/history',
  );
  static const ApiRoute caseMediaUploadUrl = ApiRoute(
    'POST',
    '/cases/{caseId}/media-upload-url',
  );
  static const ApiRoute confirmCaseMedia = ApiRoute(
    'POST',
    '/cases/{caseId}/media',
  );
  static const ApiRoute listCaseMedia = ApiRoute(
    'GET',
    '/cases/{caseId}/media',
  );
  /// Deletes one photo; the object key goes in the `key` query parameter.
  static const ApiRoute deleteCaseMedia = ApiRoute(
    'DELETE',
    '/cases/{caseId}/media',
  );
  static const ApiRoute poster = ApiRoute('GET', '/cases/{caseId}/poster');
  static const ApiRoute report = ApiRoute('GET', '/cases/{caseId}/report');
  static const ApiRoute publish = ApiRoute('POST', '/cases/{caseId}/publish');
  static const ApiRoute retryPublish = ApiRoute(
    'POST',
    '/cases/{caseId}/publish/{channel}/retry',
  );
  static const ApiRoute createSighting = ApiRoute(
    'POST',
    '/cases/{caseId}/sightings',
  );
  static const ApiRoute listSightings = ApiRoute(
    'GET',
    '/cases/{caseId}/sightings',
  );
  static const ApiRoute sightingMediaUploadUrl = ApiRoute(
    'POST',
    '/sightings/media-upload-url',
  );
  static const ApiRoute publicCases = ApiRoute(
    'GET',
    '/public/cases',
    auth: false,
  );

  /// Public contact data; accepts `country` and `lang` query parameters.
  static const ApiRoute infoContent = ApiRoute(
    'GET',
    '/public/info-content',
    auth: false,
  );
  static const ApiRoute getMe = ApiRoute('GET', '/users/me');
  static const ApiRoute updateMe = ApiRoute('PUT', '/users/me');
  static const ApiRoute whatsappCode = ApiRoute(
    'POST',
    '/users/me/whatsapp/code',
  );
  static const ApiRoute whatsappVerify = ApiRoute(
    'POST',
    '/users/me/whatsapp/verify',
  );
  static const ApiRoute caseVerificationRequest = ApiRoute(
    'POST',
    '/cases/verification/request',
  );
  static const ApiRoute caseVerificationConfirm = ApiRoute(
    'POST',
    '/cases/verification/confirm',
  );
  static const ApiRoute adminUsers = ApiRoute('GET', '/admin/users');
  static const ApiRoute adminUserStatus = ApiRoute(
    'PUT',
    '/admin/users/{userSub}/status',
  );
  static const ApiRoute adminStats = ApiRoute('GET', '/admin/stats');
  static const ApiRoute adminUserStats = ApiRoute(
    'GET',
    '/admin/users/{userSub}/stats',
  );

  static const ApiRoute adminInfoContent = ApiRoute(
    'GET',
    '/admin/info-content',
  );
  static const ApiRoute adminPutContact = ApiRoute(
    'PUT',
    '/admin/info-content/contacts/{countryCode}/{contactId}',
  );
  static const ApiRoute adminDeleteContact = ApiRoute(
    'DELETE',
    '/admin/info-content/contacts/{countryCode}/{contactId}',
  );
  static const ApiRoute adminPutInfoConfig = ApiRoute(
    'PUT',
    '/admin/info-content/config',
  );

  static const ApiRoute adminSyncStatus = ApiRoute('GET', '/admin/sync/status');
  static const ApiRoute adminSyncCases = ApiRoute('GET', '/admin/sync/cases');
  static const ApiRoute adminSyncErrors = ApiRoute('GET', '/admin/sync/errors');

  static const List<ApiRoute> all = <ApiRoute>[
    createCase,
    listCases,
    getCase,
    updateCase,
    updateCaseStatus,
    caseHistory,
    caseMediaUploadUrl,
    confirmCaseMedia,
    listCaseMedia,
    deleteCaseMedia,
    poster,
    report,
    publish,
    retryPublish,
    createSighting,
    listSightings,
    sightingMediaUploadUrl,
    publicCases,
    getMe,
    updateMe,
    whatsappCode,
    whatsappVerify,
    caseVerificationRequest,
    caseVerificationConfirm,
    adminUsers,
    adminUserStatus,
    adminStats,
    adminUserStats,
    infoContent,
    adminInfoContent,
    adminPutContact,
    adminDeleteContact,
    adminPutInfoConfig,
    adminSyncStatus,
    adminSyncCases,
    adminSyncErrors,
  ];
}
