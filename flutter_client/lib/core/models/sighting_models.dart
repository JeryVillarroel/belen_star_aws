import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

/// Media item of a sighting. [status] is the analysis status, for example
/// `VIDEO_PENDIENTE_REVISION_MANUAL`, `SIN_ROSTRO_DETECTADO`,
/// `CASO_SIN_FOTO_PRINCIPAL`, or `ERROR_ANALISIS`; it is empty when unknown.
class SightingMedia extends Equatable {
  const SightingMedia({required this.url, this.status = ''});

  factory SightingMedia.fromJson(Map<String, dynamic> json) => SightingMedia(
        url: str(json['url']),
        status: str(json['status']),
      );

  final String url;
  final String status;

  Map<String, dynamic> toJson() => {'url': url, 'status': status};

  @override
  List<Object?> get props => [url, status];
}

class ReporterInfo extends Equatable {
  const ReporterInfo({this.email = '', this.phone = '', this.name});

  factory ReporterInfo.fromJson(Map<String, dynamic> json) => ReporterInfo(
        email: str(json['email']),
        phone: str(json['phone']),
        name: strOrNull(json['name']),
      );

  final String email;
  final String phone;
  final String? name;

  Map<String, dynamic> toJson() =>
      compact({'email': email, 'phone': phone, 'name': name});

  @override
  List<Object?> get props => [email, phone, name];
}

/// Sighting of `GET /cases/{caseId}/sightings`.
class Sighting extends Equatable {
  const Sighting({
    required this.sightingId,
    required this.lat,
    required this.lon,
    required this.description,
    required this.reportedAt,
    this.address,
    this.seenAt,
    this.matchScore,
    this.likelyMatch = false,
    this.media = const [],
    this.reporter = const ReporterInfo(),
  });

  factory Sighting.fromJson(Map<String, dynamic> json) {
    final loc = asMap(json['location']);
    final details = asMap(json['matchDetails'] ?? json['analysis']);
    final statusByKey = <String, String>{
      for (final i in mapList(details['items']))
        if (i['key'] is String) i['key'] as String: str(i['status']),
    };
    final keys = stringList(json['mediaKeys']);
    final urls = stringList(json['mediaUrls']);
    final List<SightingMedia> media;
    if (json['media'] is List) {
      media = [for (final m in mapList(json['media'])) SightingMedia.fromJson(m)];
    } else {
      media = [
        for (var i = 0; i < urls.length; i++)
          SightingMedia(
            url: urls[i],
            status: i < keys.length ? (statusByKey[keys[i]] ?? '') : '',
          ),
      ];
    }
    return Sighting(
      sightingId: str(json['sightingId']),
      lat: doubleOr(loc['lat'] ?? json['lat']),
      lon: doubleOr(loc['lon'] ?? json['lon']),
      address: strOrNull(loc['address'] ?? json['address']),
      description: str(json['description']),
      seenAt: dateOrNull(json['seenAt']),
      reportedAt: dateOr(json['createdAt'] ?? json['reportedAt']),
      matchScore: doubleOrNull(json['matchScore'] ?? details['matchScore']),
      likelyMatch: boolOr(json['likelyMatch'] ?? details['likelyMatch']),
      media: media,
      reporter: ReporterInfo.fromJson(asMap(json['reporter'])),
    );
  }

  final String sightingId;
  final double lat;
  final double lon;
  final String? address;
  final String description;
  final DateTime? seenAt;
  final DateTime reportedAt;

  /// `null` when the score is not available (Requirement 13.10).
  final double? matchScore;
  final bool likelyMatch;
  final List<SightingMedia> media;
  final ReporterInfo reporter;

  /// Time used to order sightings: the sighting time when known, else the report time.
  DateTime get effectiveTime => seenAt ?? reportedAt;

  Map<String, dynamic> toJson() => compact({
        'sightingId': sightingId,
        'location': compact({'lat': lat, 'lon': lon, 'address': address}),
        'description': description,
        'seenAt': isoOrNull(seenAt),
        'createdAt': reportedAt.toUtc().toIso8601String(),
        'matchScore': matchScore,
        'likelyMatch': likelyMatch,
        'media': [for (final m in media) m.toJson()],
        'reporter': reporter.toJson(),
      });

  @override
  List<Object?> get props => [
        sightingId,
        lat,
        lon,
        address,
        description,
        seenAt,
        reportedAt,
        matchScore,
        likelyMatch,
        media,
        reporter,
      ];
}
