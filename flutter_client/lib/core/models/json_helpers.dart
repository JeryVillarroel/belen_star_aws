/// Tolerant JSON readers: a missing key, a wrong type or `null` never throws.
library;

String str(Object? v, [String fallback = '']) =>
    v is String ? v : (v is num || v is bool ? v.toString() : fallback);

String? strOrNull(Object? v) {
  if (v == null) return null;
  if (v is String) return v;
  if (v is num || v is bool) return v.toString();
  return null;
}

int? intOrNull(Object? v) {
  if (v is int) return v;
  if (v is num && v.isFinite) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

int intOr(Object? v, [int fallback = 0]) => intOrNull(v) ?? fallback;

double? doubleOrNull(Object? v) {
  if (v is num && v.isFinite) return v.toDouble();
  if (v is String) {
    final d = double.tryParse(v);
    if (d != null && d.isFinite) return d;
  }
  return null;
}

double doubleOr(Object? v, [double fallback = 0]) =>
    doubleOrNull(v) ?? fallback;

bool boolOr(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is String) {
    if (v == 'true') return true;
    if (v == 'false') return false;
  }
  return fallback;
}

/// Parses an ISO 8601 string (or epoch milliseconds) to a UTC [DateTime].
DateTime? dateOrNull(Object? v) {
  DateTime? d;
  if (v is String) {
    d = DateTime.tryParse(v);
  } else if (v is int) {
    d = DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
  }
  return d?.toUtc();
}

/// Epoch zero in UTC, used when a mandatory timestamp is absent.
final DateTime epochUtc = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

DateTime dateOr(Object? v) => dateOrNull(v) ?? epochUtc;

String? isoOrNull(DateTime? d) => d?.toUtc().toIso8601String();

Map<String, dynamic> asMap(Object? v) {
  if (v is Map) {
    return v.map((k, value) => MapEntry(k.toString(), value));
  }
  return const <String, dynamic>{};
}

List<String> stringList(Object? v) {
  if (v is! List) return const <String>[];
  return [
    for (final e in v)
      if (e is String) e,
  ];
}

List<Map<String, dynamic>> mapList(Object? v) {
  if (v is! List) return const <Map<String, dynamic>>[];
  return [
    for (final e in v)
      if (e is Map) asMap(e),
  ];
}

/// Removes entries whose value is `null`.
Map<String, dynamic> compact(Map<String, dynamic> m) {
  return {
    for (final e in m.entries)
      if (e.value != null) e.key: e.value,
  };
}
