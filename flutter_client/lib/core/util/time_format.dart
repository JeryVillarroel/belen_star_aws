/// Time display helpers. The visible text is local, the hover text is the
/// UTC ISO-8601 value of the same instant (Req 9.8).
class TimeDisplay {
  const TimeDisplay({required this.local, required this.utcIso});

  /// Local text, `YYYY-MM-DD HH:mm`.
  final String local;

  /// UTC ISO-8601 text, e.g. `2025-01-31T14:05:00.000Z`.
  final String utcIso;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// UTC ISO-8601 representation of [instant] (hover text).
String utcIsoString(DateTime instant) => instant.toUtc().toIso8601String();

/// Local text for [instant]. When [offset] is given it is used instead of the
/// device time zone (useful for tests); otherwise `toLocal()` applies.
String formatLocalTime(DateTime instant, {Duration? offset}) {
  final DateTime shifted = offset == null
      ? instant.toLocal()
      : instant.toUtc().add(offset);
  return '${shifted.year.toString().padLeft(4, '0')}-${_two(shifted.month)}-'
      '${_two(shifted.day)} ${_two(shifted.hour)}:${_two(shifted.minute)}';
}

/// Parses a server timestamp. Returns null when it is empty or malformed.
DateTime? parseInstant(String? value) {
  if (value == null || value.isEmpty) return null;
  return DateTime.tryParse(value)?.toUtc();
}

/// Builds the local text and the UTC ISO hover text for [instant].
TimeDisplay timeDisplay(DateTime instant, {Duration? offset}) => TimeDisplay(
      local: formatLocalTime(instant, offset: offset),
      utcIso: utcIsoString(instant),
    );
