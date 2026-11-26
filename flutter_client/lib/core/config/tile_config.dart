/// Pure resolver for map tile URL templates.
///
/// No I/O and no logging. The key is inserted exactly as given (no
/// URL-encoding).
abstract final class TileConfig {
  static const String keyPlaceholder = '{apiKey}';

  /// [template] of `''` means the define was not provided.
  static String resolve({
    required String template,
    required String apiKey,
    required String fallback,
  }) {
    if (template.isEmpty) return fallback;
    if (!template.contains(keyPlaceholder)) return template;
    if (apiKey.isEmpty) return fallback;
    return template.replaceAll(keyPlaceholder, apiKey);
  }
}
