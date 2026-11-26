import 'package:geolocator/geolocator.dart';

/// Source of the browser location for the sighting form (Req 13.3).
/// Returns null when permission is denied or location is unavailable.
/// Never throws.
typedef BrowserLocation = Future<({double lat, double lon})?> Function();

Future<({double lat, double lon})?> geolocatorBrowserLocation() async {
  try {
    LocationPermission p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied ||
        p == LocationPermission.deniedForever) {
      return null;
    }
    final Position pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    );
    return (lat: pos.latitude, lon: pos.longitude);
  } catch (_) {
    return null;
  }
}
