import 'package:dio/dio.dart';
import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/network/api_routes.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/interceptors/interceptors.dart';
import 'package:belen_star/core/network/log_redactor.dart';
import 'package:belen_star/core/network/token_refresher.dart';

/// Timeout for connect, send, and receive (Req 4.8).
const Duration kHttpTimeout = Duration(seconds: 30);

BaseOptions _baseOptions([String? baseUrl]) => BaseOptions(
      baseUrl: baseUrl ?? '',
      connectTimeout: kHttpTimeout,
      sendTimeout: kHttpTimeout,
      receiveTimeout: kHttpTimeout,
    );

/// Dedicated Dio for S3 presigned PUT: no auth, no refresh (Req 12.8).
Dio createS3Dio({HttpClientAdapter? adapter, bool? logEnabled}) {
  final Dio dio = Dio(_baseOptions());
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.addAll(<Interceptor>[
    HttpsGuard(),
    ErrorInterceptor(),
    RedactingLogger(enabled: logEnabled),
  ]);
  return dio;
}

/// Typed wrapper over Dio for the Platform API.
class ApiClient {
  ApiClient({
    required this.tokens,
    String? baseUrl,
    HttpClientAdapter? adapter,
    bool? logEnabled,
  }) : dio = Dio(_baseOptions(baseUrl ?? AppConfig.apiBaseUrl)) {
    final String url = baseUrl ?? AppConfig.apiBaseUrl;
    assert(Uri.parse(url).scheme == 'https', 'API base URL must be HTTPS');
    final String host = Uri.parse(url).host;
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors.addAll(<Interceptor>[
      HttpsGuard(),
      AuthInterceptor(apiHost: host, tokens: tokens),
      RefreshInterceptor(dio: dio, apiHost: host, tokens: tokens),
      ErrorInterceptor(),
      RedactingLogger(enabled: logEnabled),
    ]);
  }

  final Dio dio;
  final TokenRefresher tokens;

  /// Calls [route]; throws a [Failure] on any error.
  Future<Response<T>> call<T>(
    ApiRoute route, {
    Map<String, String> pathParams = const <String, String>{},
    Map<String, dynamic>? query,
    Object? data,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    bool acceptNotModified = false,
    Duration? timeout,
  }) async {
    try {
      return await dio.request<T>(
        route.build(pathParams),
        data: data,
        queryParameters: query,
        cancelToken: cancelToken,
        options: Options(
          method: route.method,
          headers: headers,
          sendTimeout: timeout,
          receiveTimeout: timeout,
          validateStatus: acceptNotModified
              ? (int? s) => s != null && ((s >= 200 && s < 300) || s == 304)
              : null,
          extra: <String, dynamic>{kExtraAuth: route.auth},
        ),
      );
    } on DioException catch (e) {
      final Object? f = e.error;
      throw f is Failure ? f : const UnknownFailure();
    }
  }
}
