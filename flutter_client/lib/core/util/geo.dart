/// Formats a distance in kilometers with exactly one decimal place (Req 8.3).
/// Negative or non-finite values are treated as 0.
String formatDistanceKm(double km) {
  final double v = (km.isFinite && km > 0) ? km : 0;
  return v.toStringAsFixed(1);
}

/// Distance text with unit, e.g. `3.4 km`.
String formatDistanceKmLabel(double km) => '${formatDistanceKm(km)} km';
