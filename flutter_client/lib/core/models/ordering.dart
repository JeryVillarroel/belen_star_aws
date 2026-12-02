import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';

/// History entries sorted by ascending timestamp (Requirement 9.5).
/// Returns a new list; the sort is stable for equal timestamps.
List<HistoryEntry> sortHistoryAscending(Iterable<HistoryEntry> entries) =>
    _stableSort(entries, (a, b) => a.timestamp.compareTo(b.timestamp));

/// Sightings sorted newest first by [Sighting.effectiveTime] (Requirement 13.7).
/// Returns a new list; the sort is stable for equal times.
List<Sighting> sortSightingsNewestFirst(Iterable<Sighting> sightings) =>
    _stableSort(
      sightings,
      (a, b) => b.effectiveTime.compareTo(a.effectiveTime),
    );

List<T> _stableSort<T>(Iterable<T> items, int Function(T, T) compare) {
  final indexed = items.toList().asMap().entries.toList()
    ..sort((a, b) {
      final c = compare(a.value, b.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  return [for (final e in indexed) e.value];
}
