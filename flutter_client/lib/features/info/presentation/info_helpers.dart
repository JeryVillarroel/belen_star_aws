import '../data/emergency_contact.dart';

/// Groups [contacts] by `countryCode`. The group for [viewerCountry] (if any)
/// comes first; remaining groups keep first-appearance order. Contacts keep
/// their relative order and none are dropped.
Map<String, List<EmergencyContact>> groupContacts(
  List<EmergencyContact> contacts,
  String? viewerCountry,
) {
  final byCountry = <String, List<EmergencyContact>>{};
  for (final c in contacts) {
    byCountry.putIfAbsent(c.countryCode, () => []).add(c);
  }
  final viewer = viewerCountry?.toUpperCase();
  final result = <String, List<EmergencyContact>>{};
  if (viewer != null) {
    for (final e in byCountry.entries) {
      if (e.key.toUpperCase() == viewer) result[e.key] = e.value;
    }
  }
  for (final e in byCountry.entries) {
    result.putIfAbsent(e.key, () => e.value);
  }
  return result;
}

/// Latest `verifiedAt` among [contacts], as the original string, or null when
/// none has a parseable value.
String? lastReviewed(List<EmergencyContact> contacts) {
  String? best;
  DateTime? bestDate;
  for (final c in contacts) {
    final raw = c.verifiedAt;
    if (raw == null) continue;
    final d = DateTime.tryParse(raw);
    if (d == null) continue;
    if (bestDate == null || d.isAfter(bestDate)) {
      bestDate = d;
      best = raw;
    }
  }
  return best;
}

/// Returns the text for [lang] ('es' or 'en'); falls back to the other
/// language when the requested one is null or blank. Null if both are empty.
String? localizedText(String? es, String? en, String lang) {
  String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s;
  final e = clean(es);
  final n = clean(en);
  return lang == 'es' ? (e ?? n) : (n ?? e);
}

/// True when at least one contact is flagged as example data.
bool hasExampleContacts(List<EmergencyContact> contacts) =>
    contacts.any((c) => c.isExample);
