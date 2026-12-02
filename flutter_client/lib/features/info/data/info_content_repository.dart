import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_routes.dart';
import '../../../core/network/failure.dart';
import '../../../core/storage/key_value_store.dart';
import 'builtin_fallback.dart';
import 'info_content_response.dart';
import 'site_config.dart';

/// How long a stored body is reused without a new request (Req 22.2).
const Duration kInfoCacheTtl = Duration(minutes: 5);

/// Maximum time for one Content_API request.
const Duration kInfoRequestTimeout = Duration(seconds: 10);

/// Prefix of the local-storage key; one entry per country.
const String kInfoCacheKeyPrefix = 'info_content_cache_v1_';

/// Where the data of an [InfoContentResult] came from.
enum InfoContentSource {
  /// Stored body no older than 5 minutes, or a body just received.
  fresh,

  /// Stored body served because the network request failed or was offline.
  staleCache,

  /// [kBuiltInFallbackContacts]: no network and no stored body.
  builtInFallback,
}

/// Contact data plus its origin.
class InfoContentResult {
  const InfoContentResult({
    required this.content,
    required this.source,
    this.cachedAt,
  });

  final InfoContentResponse content;
  final InfoContentSource source;

  /// When the stored body was last confirmed. Null for the fallback.
  /// Shown to the Visitor when [source] is [InfoContentSource.staleCache].
  final DateTime? cachedAt;
}

/// What to do next, given the cache state (Req 22.2 to 22.4).
enum FetchStrategy {
  serveFreshCache,
  fetchWithEtag,
  fetchFresh,
  serveStaleOffline,
}

/// Pure decision from cache age and connectivity.
FetchStrategy decideFetchStrategy({
  required DateTime? cachedAt,
  required DateTime now,
  required bool hasNetwork,
}) {
  if (!hasNetwork) {
    return cachedAt == null
        ? FetchStrategy.fetchFresh
        : FetchStrategy.serveStaleOffline;
  }
  if (cachedAt == null) return FetchStrategy.fetchFresh;
  final Duration age = now.difference(cachedAt);
  return age <= kInfoCacheTtl
      ? FetchStrategy.serveFreshCache
      : FetchStrategy.fetchWithEtag;
}

abstract class InfoContentRepository {
  /// Cached-first read with the 5-minute, ETag and offline rules of
  /// Requirement 22. Never throws: the last resort is the Built_In_Fallback.
  Future<InfoContentResult> fetch({String? countryCode, String? lang});
}

class ApiInfoContentRepository implements InfoContentRepository {
  ApiInfoContentRepository({
    required this.api,
    required this.store,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiClient api;
  final KeyValueStore store;
  final DateTime Function() _clock;

  @override
  Future<InfoContentResult> fetch({String? countryCode, String? lang}) async {
    final String key = _cacheKey(countryCode, lang);
    final _CacheEntry? cache = await _readCache(key);
    final DateTime now = _clock();

    final FetchStrategy strategy = decideFetchStrategy(
      cachedAt: cache?.cachedAt,
      now: now,
      hasNetwork: true,
    );
    if (strategy == FetchStrategy.serveFreshCache && cache != null) {
      return InfoContentResult(
        content: cache.content,
        source: InfoContentSource.fresh,
        cachedAt: cache.cachedAt,
      );
    }

    try {
      final String? etag = strategy == FetchStrategy.fetchWithEtag
          ? cache?.etag
          : null;
      final Response<dynamic> res = await _request(countryCode, lang, etag);
      if (res.statusCode == 304 && cache != null) {
        final _CacheEntry renewed = cache.renewed(now);
        await _writeCache(key, renewed);
        return InfoContentResult(
          content: renewed.content,
          source: InfoContentSource.fresh,
          cachedAt: now,
        );
      }
      final Object? body = res.data is String
          ? jsonDecode(res.data as String)
          : res.data;
      final InfoContentResponse content = InfoContentResponse.parse(body);
      await _writeCache(
        key,
        _CacheEntry(
          content: content,
          etag: res.headers.value('etag'),
          cachedAt: now,
        ),
      );
      return InfoContentResult(
        content: content,
        source: InfoContentSource.fresh,
        cachedAt: now,
      );
    } on Failure {
      return _degraded(cache);
    } on TimeoutException {
      return _degraded(cache);
    } on FormatException {
      return _degraded(cache);
    }
  }

  Future<Response<dynamic>> _request(
    String? countryCode,
    String? lang,
    String? etag,
  ) {
    final CancelToken cancel = CancelToken();
    final Timer timer = Timer(
      kInfoRequestTimeout,
      () => cancel.cancel('timeout'),
    );
    return api
        .call<dynamic>(
          ApiRoutes.infoContent,
          query: <String, dynamic>{
            if (countryCode != null && countryCode.isNotEmpty)
              'country': countryCode,
            if (lang != null && lang.isNotEmpty) 'lang': lang,
          },
          // Only conditional headers: no Authorization, no cookie (Req 22.5).
          headers: <String, dynamic>{
            if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
          },
          acceptNotModified: true,
          timeout: kInfoRequestTimeout,
          cancelToken: cancel,
        )
        .timeout(kInfoRequestTimeout)
        .whenComplete(timer.cancel);
  }

  InfoContentResult _degraded(_CacheEntry? cache) {
    if (cache != null) {
      return InfoContentResult(
        content: cache.content,
        source: InfoContentSource.staleCache,
        cachedAt: cache.cachedAt,
      );
    }
    return const InfoContentResult(
      content: InfoContentResponse(
        contacts: kBuiltInFallbackContacts,
        config: SiteConfig(),
        sources: [],
      ),
      source: InfoContentSource.builtInFallback,
    );
  }

  String _cacheKey(String? countryCode, String? lang) =>
      '$kInfoCacheKeyPrefix${(countryCode ?? 'all').toUpperCase()}_${lang ?? 'all'}';

  Future<_CacheEntry?> _readCache(String key) async {
    try {
      final String? raw = await store.read(key);
      if (raw == null) return null;
      final Object? json = jsonDecode(raw);
      if (json is! Map) return null;
      final DateTime? at = DateTime.tryParse('${json['cachedAt']}');
      if (at == null) return null;
      return _CacheEntry(
        content: InfoContentResponse.parse(json['body']),
        etag: json['etag'] as String?,
        cachedAt: at,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> _writeCache(String key, _CacheEntry entry) async {
    try {
      await store.write(
        key,
        jsonEncode(<String, dynamic>{
          'body': entry.content.toJson(),
          'etag': entry.etag,
          'version': entry.content.version,
          'cachedAt': entry.cachedAt.toUtc().toIso8601String(),
        }),
      );
    } catch (_) {
      // Storage may be full or unavailable; the fresh data is still returned.
    }
  }
}

class _CacheEntry {
  const _CacheEntry({
    required this.content,
    required this.etag,
    required this.cachedAt,
  });

  final InfoContentResponse content;
  final String? etag;
  final DateTime cachedAt;

  _CacheEntry renewed(DateTime at) =>
      _CacheEntry(content: content, etag: etag, cachedAt: at);
}
