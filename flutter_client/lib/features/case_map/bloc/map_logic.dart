import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/time_format.dart';

/// Bright Golden Yellow of every Sighting_Marker (Req 9.14, 13.11).
const int sightingMarkerColor = 0xFFFFD100;

const double lastSeenMarkerSize = 44;
const double sightingMarkerSize = 32;
const double likelyMatchMarkerSize = 44;

/// Sightings inside [filter] (Req 9.18). [now] is injectable for tests.
/// `custom` bounds are inclusive; a missing bound is open.
List<Sighting> filterSightings(
  Iterable<Sighting> sightings,
  SightingFilter filter, {
  DateTime? now,
}) {
  final DateTime ref = (now ?? DateTime.now()).toUtc();
  bool keep(Sighting s) {
    final DateTime t = s.effectiveTime.toUtc();
    switch (filter.kind) {
      case FilterKind.all:
        return true;
      case FilterKind.last24h:
        return !t.isBefore(ref.subtract(const Duration(hours: 24))) &&
            !t.isAfter(ref);
      case FilterKind.last7d:
        return !t.isBefore(ref.subtract(const Duration(days: 7))) &&
            !t.isAfter(ref);
      case FilterKind.custom:
        final from = filter.from?.toUtc();
        final to = filter.to?.toUtc();
        if (from != null && t.isBefore(from)) return false;
        if (to != null && t.isAfter(to)) return false;
        return true;
    }
  }

  return sightings.where(keep).toList();
}

/// Sightings sorted by ascending time (stable) for the chronological path.
List<Sighting> chronological(Iterable<Sighting> sightings) {
  final indexed = sightings.toList().asMap().entries.toList()
    ..sort((a, b) {
      final c = a.value.effectiveTime.compareTo(b.value.effectiveTime);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  return [for (final e in indexed) e.value];
}

/// Sighting markers in ascending time order with `order` 1..n (Req 9.19).
List<MapMarker> sightingMarkers(Iterable<Sighting> sightings) {
  final sorted = chronological(sightings);
  return [
    for (var i = 0; i < sorted.length; i++)
      MapMarker(
        kind: MarkerKind.sighting,
        lat: sorted[i].lat,
        lon: sorted[i].lon,
        time: sorted[i].effectiveTime,
        sightingId: sorted[i].sightingId,
        order: i + 1,
        likelyMatch: sorted[i].likelyMatch,
      ),
  ];
}

/// Path points: Last_Seen first, then sightings by ascending time (Req 9.19).
List<MapMarker> pathMarkers(MapMarker lastSeen, Iterable<Sighting> sightings) =>
    [lastSeen, ...sightingMarkers(sightings)];

/// Pure styling data for one marker (Req 9.14, 9.15, 9.19).
class MarkerStyle {
  const MarkerStyle({
    required this.kind,
    required this.size,
    this.colorValue,
    this.accentRing = false,
    this.badge = false,
    this.orderNumber,
  });

  final MarkerKind kind;

  /// ARGB color; `null` means the theme action color (Last_Seen pin).
  final int? colorValue;
  final double size;

  /// Ring drawn with the theme accent color.
  final bool accentRing;
  final bool badge;

  /// Shown on the marker only when the path option is on.
  final int? orderNumber;

  /// Last_Seen is a pin, sightings are circles.
  bool get isPin => kind == MarkerKind.lastSeen;

  @override
  bool operator ==(Object other) =>
      other is MarkerStyle &&
      other.kind == kind &&
      other.size == size &&
      other.colorValue == colorValue &&
      other.accentRing == accentRing &&
      other.badge == badge &&
      other.orderNumber == orderNumber;

  @override
  int get hashCode =>
      Object.hash(kind, size, colorValue, accentRing, badge, orderNumber);
}

MarkerStyle markerStyleFor(MapMarker marker, {bool showPath = false}) {
  if (marker.kind == MarkerKind.lastSeen) {
    return const MarkerStyle(kind: MarkerKind.lastSeen, size: lastSeenMarkerSize);
  }
  return MarkerStyle(
    kind: MarkerKind.sighting,
    colorValue: sightingMarkerColor,
    size: marker.likelyMatch ? likelyMatchMarkerSize : sightingMarkerSize,
    accentRing: marker.likelyMatch,
    badge: marker.likelyMatch,
    orderNumber: showPath ? marker.order : null,
  );
}

String _coord(double v) => v.toStringAsFixed(5);

/// Semantic label with type, time, and coordinates (Req 9.29).
/// [typeLabel] is the localized marker type (for example "Last seen").
String markerSemanticLabel({
  required String typeLabel,
  required double lat,
  required double lon,
  DateTime? time,
  Duration? offset,
  String? timeUnknownLabel,
  int? order,
}) {
  final String when = time == null
      ? (timeUnknownLabel ?? '-')
      : formatLocalTime(time, offset: offset);
  final String head = order == null ? typeLabel : '$typeLabel $order';
  return '$head, $when, ${_coord(lat)}, ${_coord(lon)}';
}
