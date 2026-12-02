import 'package:dio/dio.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/network/failure_mapper.dart';
import 'package:belen_star/core/network/token_refresher.dart';

/// Option key set by [ApiClient] from `ApiRoute.auth`.
const String kExtraAuth = 'auth';

/// Option key marking a request already replayed after a refresh.
const String kExtraRetried = 'retried';

/// Rejects any non-HTTPS URL before it is sent (Req 17.1).
class HttpsGuard extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.uri.scheme != 'https') {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: const UnknownFailure(),
          message: 'Only HTTPS requests are allowed.',
        ),
        true,
      );
      return;
    }
    handler.next(options);
  }
}

/// Adds the ID token only to `auth: true` requests sent to the API host
/// (Req 4.1, 4.2, 12.8).
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.apiHost, required this.tokens});
  final String apiHost;
  final TokenRefresher tokens;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.remove('Authorization');
    options.headers.remove('authorization');
    if (options.extra[kExtraAuth] == true && options.uri.host == apiHost) {
      final String? token = tokens.idToken;
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = token;
      }
    }
    handler.next(options);
  }
}

/// On 401 refreshes the Session once (shared in-flight future) and replays
/// the original request once (Req 4.3, 4.4).
class RefreshInterceptor extends Interceptor {
  RefreshInterceptor({
    required this.dio,
    required this.apiHost,
    required this.tokens,
  });
  final Dio dio;
  final String apiHost;
  final TokenRefresher tokens;
  Future<String>? _inFlight;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final RequestOptions req = err.requestOptions;
    final bool eligible =
        err.response?.statusCode == 401 &&
        req.extra[kExtraAuth] == true &&
        req.extra[kExtraRetried] != true &&
        req.uri.host == apiHost &&
        tokens.canRefresh;
    if (!eligible) {
      handler.next(err);
      return;
    }
    try {
      await (_inFlight ??= _refresh());
    } catch (_) {
      handler.reject(
        DioException(
          requestOptions: req,
          response: err.response,
          type: DioExceptionType.badResponse,
          error: const SessionExpiredFailure(
            message: 'Your session expired. Please sign in again.',
          ),
        ),
      );
      return;
    }
    try {
      final Response<dynamic> res = await dio.fetch<dynamic>(
        req.copyWith(
          extra: <String, dynamic>{...req.extra, kExtraRetried: true},
        ),
      );
      handler.resolve(res);
    } on DioException catch (e) {
      handler.reject(e);
    }
  }

  Future<String> _refresh() async {
    try {
      return await tokens.refresh();
    } catch (_) {
      tokens.onSessionExpired();
      rethrow;
    } finally {
      _inFlight = null;
    }
  }
}

/// Converts every [DioException] into one carrying a [Failure] in `error`
/// (Req 4.5 to 4.9).
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.error is Failure) {
      handler.next(err);
      return;
    }
    final bool timeout =
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout;
    final bool connection = err.response == null && !timeout;
    final Failure failure = mapFailure(
      err.response?.statusCode,
      err.response?.data,
      isTimeout: timeout,
      isConnection: connection,
    );
    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: failure,
        message: failure.message,
      ),
    );
  }
}
