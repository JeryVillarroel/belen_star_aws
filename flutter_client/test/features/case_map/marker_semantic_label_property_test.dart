import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:glados/glados.dart';

void main() {
  // Feature: flutter-web-client, Property 28: Marker semantic label
  // **Validates: Requirements 9.28, 9.29**
  Glados3(any.intInRange(0, 1 << 20), any.intInRange(0, 1 << 20), any.bool,
          ExploreConfig(numRuns: 200))
      .test('label contains type, time and both coordinates', (a, b, hasTime) {
    final double lat = (a % 18001) / 100.0 - 90.0;
    final double lon = (b % 36001) / 100.0 - 180.0;
    final DateTime? time = hasTime
        ? DateTime.utc(2020).add(Duration(minutes: a + b))
        : null;
    final Duration offset = Duration(minutes: ((a % 57) - 28) * 30);
    const String type = 'Sighting';

    final String label = markerSemanticLabel(
      typeLabel: type,
      lat: lat,
      lon: lon,
      time: time,
      offset: offset,
      order: a % 3 == 0 ? null : a % 50 + 1,
    );

    expect(label, isNotEmpty);
    expect(label, contains(type));
    expect(label, contains(lat.toStringAsFixed(5)));
    expect(label, contains(lon.toStringAsFixed(5)));
    if (time != null) {
      final String t = formatLocalTime(time, offset: offset);
      expect(t, isNotEmpty);
      expect(label, contains(t));
    }
  });
}
