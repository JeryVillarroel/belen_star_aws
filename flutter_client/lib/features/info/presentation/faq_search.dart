/// Pure search normalizer: lower-cases, folds common Latin accents and
/// collapses whitespace. Idempotent: `f(f(x)) == f(x)`.
String normalizeForSearch(String input) {
  const from = 'áàäâãåéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaaeeeeiiiiooooouuuunc';
  final buf = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buf.write(i >= 0 ? to[i] : ch);
  }
  // Drop combining diacritical marks (decomposed input).
  final noMarks = buf.toString().replaceAll(RegExp('[\u0300-\u036f]'), '');
  return noMarks.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// True when [haystack] contains the normalized [query] (empty query matches).
bool faqMatches(String query, String haystack) {
  final q = normalizeForSearch(query);
  return q.isEmpty || normalizeForSearch(haystack).contains(q);
}
