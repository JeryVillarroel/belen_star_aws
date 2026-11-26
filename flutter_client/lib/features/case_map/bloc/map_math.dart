import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Geometry helpers of the Case_Map (Req 9.13).
class MapMath {
  const MapMath._();

  /// Zoom used when there is a single point (degenerate bounds).
  static const double singlePointZoom = 15;

  /// Padding in logical pixels applied when fitting bounds.
  static const double fitPadding = 48;

  /// Bounds containing every point, or `null` when [points] is empty.
  /// A single point gives a degenerate bounds (south-west == north-east).
  static LatLngBounds? boundsOf(Iterable<LatLng> points) {
    final list = points.toList();
    if (list.isEmpty) return null;
    return LatLngBounds.fromPoints(list);
  }

  /// True when the bounds collapse to one point, so the camera must use
  /// [singlePointZoom] instead of fitting.
  static bool isSinglePoint(LatLngBounds bounds) =>
      bounds.south == bounds.north && bounds.west == bounds.east;
}
