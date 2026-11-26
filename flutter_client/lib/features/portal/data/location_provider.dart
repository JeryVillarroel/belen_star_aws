import 'package:geolocator/geolocator.dart';

/// A geographic position in degrees.
typedef GeoPoint = ({double lat, double lon});

/// Source of the browser location (Req 8.3, 8.4).
abstract class LocationProvider {
  /// Returns the position, or null when permission is denied or location is
  /// not available. Never throws.
  Future<GeoPoint?> current();
}

/// Uses `navigator.geolocation` on the web through `geolocator`.
class GeolocatorLocationProvider implements LocationProvider {
  const GeolocatorLocationProvider({this.timeout = const Duration(seconds: 10)});

  final Duration timeout;

  @override
  Future<GeoPoint?> current() async {
    try {
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        return null;
      }
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: LocationAccuracy.low, timeLimit: timeout),
      );
      return (lat: pos.latitude, lon: pos.longitude);
    } catch (_) {
      return null;
    }
  }
}
