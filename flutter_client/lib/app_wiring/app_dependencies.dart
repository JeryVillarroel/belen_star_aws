import 'package:dio/dio.dart';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';
import 'package:belen_star/features/auth/data/auth_repository.dart';
import 'package:belen_star/features/auth/data/session_token_refresher.dart';
import 'package:belen_star/features/case_form/data/case_registration_repository.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/info/data/info_content_repository.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';

/// Every long-lived service of the Client, created once at start.
///
/// Tests pass fakes for [store], [browserMetadata], [locationProvider] and a
/// [HttpClientAdapter] so no network call leaves the process.
class AppDependencies {
  AppDependencies({
    required this.store,
    required this.refresher,
    required this.api,
    required this.auth,
    required this.users,
    required this.cases,
    required this.caseRegistration,
    required this.caseMap,
    required this.sightings,
    required this.publish,
    required this.admin,
    required this.portal,
    required this.infoContent,
    required this.mediaUploader,
    required this.locationProvider,
    required this.browserMetadata,
  });

  /// Wires the production graph. [adapter] replaces the HTTP adapter of the
  /// API, Cognito and S3 Dio instances.
  factory AppDependencies.create({
    required KeyValueStore store,
    HttpClientAdapter? adapter,
    BrowserMetadata? browserMetadata,
    LocationProvider? locationProvider,
    bool? logEnabled,
  }) {
    // Cognito and S3 use Dio instances without the auth/refresh interceptors.
    final Dio cognitoDio = Dio(BaseOptions(
      connectTimeout: kHttpTimeout,
      sendTimeout: kHttpTimeout,
      receiveTimeout: kHttpTimeout,
    ));
    if (adapter != null) cognitoDio.httpClientAdapter = adapter;
    final CognitoClient cognito = CognitoClient(cognitoDio);
    final SessionStore sessions = SessionStore(store);
    final SessionTokenRefresher refresher =
        SessionTokenRefresher(cognito, sessions);
    final ApiClient api = ApiClient(
      tokens: refresher,
      adapter: adapter,
      logEnabled: logEnabled,
    );
    return AppDependencies(
      store: store,
      refresher: refresher,
      api: api,
      auth: AuthRepository(
        cognito: cognito,
        store: sessions,
        refresher: refresher,
      ),
      users: ApiUsersRepository(api),
      cases: ApiCasesRepository(api),
      caseRegistration: ApiCaseRegistrationRepository(api),
      caseMap: ApiCaseMapRepository(api),
      sightings: ApiSightingsRepository(api),
      publish: ApiPublishRepository(api),
      admin: ApiAdminRepository(api),
      portal: ApiPortalRepository(api),
      infoContent: ApiInfoContentRepository(api: api, store: store),
      mediaUploader: MediaUploader(
        api: api,
        s3: createS3Dio(adapter: adapter, logEnabled: logEnabled),
      ),
      locationProvider: locationProvider ?? const GeolocatorLocationProvider(),
      browserMetadata: browserMetadata ?? BrowserMetadata(),
    );
  }

  final KeyValueStore store;
  final SessionTokenRefresher refresher;
  final ApiClient api;
  final AuthRepository auth;
  final UsersRepository users;
  final CasesRepository cases;
  final CaseRegistrationRepository caseRegistration;
  final CaseMapRepository caseMap;
  final SightingsRepository sightings;
  final PublishRepository publish;
  final AdminRepository admin;
  final PortalRepository portal;
  final InfoContentRepository infoContent;
  final MediaUploader mediaUploader;
  final LocationProvider locationProvider;
  final BrowserMetadata browserMetadata;
}
