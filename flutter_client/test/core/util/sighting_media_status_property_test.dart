import 'package:glados/glados.dart';

import 'package:belen_star/core/util/marker_text.dart';

void main() {
  const known = <String>[
    'VIDEO_PENDIENTE_REVISION_MANUAL',
    'SIN_ROSTRO_DETECTADO',
    'CASO_SIN_FOTO_PRINCIPAL',
    'ERROR_ANALISIS',
  ];

  // Feature: flutter-web-client, Property 36: Sighting media status labels
  // **Validates: Requirements 13.9**
  Glados(any.letterOrDigits, ExploreConfig(numRuns: 200))
      .test('arbitrary status yields non-empty label', (s) {
    expect(sightingMediaStatusLabel(s).isNotEmpty, isTrue);
    if (!known.contains(s)) {
      final generic = sightingMediaStatusLabel(s);
      for (final k in known) {
        expect(generic, isNot(sightingMediaStatusLabel(k)));
      }
    }
  });

  // Feature: flutter-web-client, Property 36: Sighting media status labels
  // **Validates: Requirements 13.9**
  Glados(any.choose(known), ExploreConfig(numRuns: 100))
      .test('known statuses have distinct specific labels', (s) {
    final label = sightingMediaStatusLabel(s);
    expect(label.isNotEmpty, isTrue);
    expect(label.contains(s), isFalse);
    expect(known.where((k) => sightingMediaStatusLabel(k) == label).length, 1);
  });

  test('null and empty status give non-empty fallback', () {
    expect(sightingMediaStatusLabel(null).isNotEmpty, isTrue);
    expect(sightingMediaStatusLabel('').isNotEmpty, isTrue);
  });
}
