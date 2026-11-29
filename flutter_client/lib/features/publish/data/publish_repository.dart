import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/network/api_client.dart';
import 'package:belen_star/core/network/api_routes.dart';

/// Result of `GET /cases/{caseId}/poster` (Req 14.1, 14.13).
/// [qrPayload] is shown as returned; the Client never builds poster data.
class PosterResult extends Equatable {
  const PosterResult({
    required this.posterUrl,
    this.posterKey,
    this.expiresInSeconds,
    this.qrPayload,
  });

  factory PosterResult.fromJson(Map<String, dynamic> json) => PosterResult(
        posterUrl: str(json['posterUrl']),
        posterKey: strOrNull(json['posterKey']),
        expiresInSeconds: json['expiresInSeconds'] is num
            ? intOr(json['expiresInSeconds'])
            : null,
        qrPayload: json['qrPayload'],
      );

  final String posterUrl;
  final String? posterKey;
  final int? expiresInSeconds;
  final Object? qrPayload;

  @override
  List<Object?> get props => [posterUrl, posterKey, expiresInSeconds];
}

/// Poster, report, publish, and retry calls (Req 14). Each method throws a
/// `Failure` on error, including a `TimeoutFailure` after 30 s.
abstract class PublishRepository {
  /// [lang] is the app language (`es` or `en`), sent as the `lang` query.
  Future<PosterResult> poster(String caseId, {String lang = 'es'});
  Future<ReportResult> report(String caseId, {String lang = 'es'});

  /// Returns one result per requested channel.
  Future<Map<Channel, PublishResult>> publish(
      String caseId, List<Channel> channels,
      {String lang = 'es'});
  Future<PublishResult> retry(String caseId, Channel channel,
      {String lang = 'es'});
}

String _normalizeLang(String lang) => lang == 'en' ? 'en' : 'es';

class ApiPublishRepository implements PublishRepository {
  ApiPublishRepository(this._api);

  final ApiClient _api;

  @override
  Future<PosterResult> poster(String caseId, {String lang = 'es'}) async {
    final res = await _api.call<dynamic>(ApiRoutes.poster,
        pathParams: {'caseId': caseId}, query: {'lang': _normalizeLang(lang)});
    return PosterResult.fromJson(asMap(res.data));
  }

  @override
  Future<ReportResult> report(String caseId, {String lang = 'es'}) async {
    final res = await _api.call<dynamic>(ApiRoutes.report,
        pathParams: {'caseId': caseId}, query: {'lang': _normalizeLang(lang)});
    return ReportResult.fromJson(asMap(res.data));
  }

  @override
  Future<Map<Channel, PublishResult>> publish(
      String caseId, List<Channel> channels,
      {String lang = 'es'}) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.publish,
      pathParams: {'caseId': caseId},
      query: {'lang': _normalizeLang(lang)},
      data: {'channels': [for (final c in channels) c.name]},
    );
    final body = asMap(res.data);
    final raw = body['results'] ?? body['publishResults'];
    if (raw is List) {
      final out = <Channel, PublishResult>{};
      for (final m in mapList(raw)) {
        final r = PublishResult.tryFromJson(m);
        if (r != null) out[r.channel] = r;
      }
      return out;

    }
    return parsePublishResults(raw);
  }

  @override
  Future<PublishResult> retry(String caseId, Channel channel,
      {String lang = 'es'}) async {
    final res = await _api.call<dynamic>(
      ApiRoutes.retryPublish,
      pathParams: {'caseId': caseId, 'channel': channel.name},
      query: {'lang': _normalizeLang(lang)},
    );
    final body = asMap(res.data);
    final inner = body['result'] is Map ? asMap(body['result']) : body;
    return PublishResult.tryFromJson(inner, channel: channel) ??
        PublishResult(channel: channel, status: PublishStatus.unknown);
  }
}
