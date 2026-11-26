import 'package:equatable/equatable.dart';

import 'package:belen_star/core/models/json_helpers.dart';

enum MarkerKind { lastSeen, sighting }

/// A point on the Case_Map.
class MapMarker extends Equatable {
  const MapMarker({
    required this.kind,
    required this.lat,
    required this.lon,
    this.time,
    this.sightingId,
    this.order,
    this.likelyMatch = false,
  });

  factory MapMarker.fromJson(Map<String, dynamic> json) => MapMarker(
        kind: json['kind'] == 'sighting'
            ? MarkerKind.sighting
            : MarkerKind.lastSeen,
        lat: doubleOr(json['lat']),
        lon: doubleOr(json['lon']),
        time: dateOrNull(json['time']),
        sightingId: strOrNull(json['sightingId']),
        order: intOrNull(json['order']),
        likelyMatch: boolOr(json['likelyMatch']),
      );

  final MarkerKind kind;
  final double lat;
  final double lon;
  final DateTime? time;
  final String? sightingId;
  final int? order;
  final bool likelyMatch;

  Map<String, dynamic> toJson() => compact({
        'kind': kind == MarkerKind.sighting ? 'sighting' : 'lastSeen',
        'lat': lat,
        'lon': lon,
        'time': isoOrNull(time),
        'sightingId': sightingId,
        'order': order,
        'likelyMatch': likelyMatch,
      });

  @override
  List<Object?> get props =>
      [kind, lat, lon, time, sightingId, order, likelyMatch];
}

enum FilterKind {
  all('all'),
  last24h('24h'),
  last7d('7d'),
  custom('custom');

  const FilterKind(this.wire);

  final String wire;

  static FilterKind parse(Object? v) {
    for (final k in FilterKind.values) {
      if (k.wire == v) return k;
    }
    return FilterKind.all;
  }
}

/// Time filter of the Case_Map (Requirement 9.18).
class SightingFilter extends Equatable {
  const SightingFilter({this.kind = FilterKind.all, this.from, this.to});

  factory SightingFilter.fromJson(Map<String, dynamic> json) => SightingFilter(
        kind: FilterKind.parse(json['kind']),
        from: dateOrNull(json['from']),
        to: dateOrNull(json['to']),
      );

  final FilterKind kind;
  final DateTime? from;
  final DateTime? to;

  Map<String, dynamic> toJson() => compact({
        'kind': kind.wire,
        'from': isoOrNull(from),
        'to': isoOrNull(to),
      });

  @override
  List<Object?> get props => [kind, from, to];
}
