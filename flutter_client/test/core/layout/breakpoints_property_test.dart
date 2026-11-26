import 'dart:math' as math;

import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:glados/glados.dart';

void main() {
  final widths = any.intInRange(320, 2561);

  // Feature: flutter-web-client, Property 2: Breakpoint layout
  // **Validates: Requirements 3.1, 3.2, 3.3, 9.27**
  Glados(widths, ExploreConfig(numRuns: 300))
      .test('classification, columns, map placement and content width', (w) {
    final b = Breakpoint.of(w.toDouble());
    final content = math.min(w.toDouble(), Breakpoint.maxContentWidth);

    if (w < 600) {
      expect(b, Breakpoint.compact);
      expect(b.columns, 1);
    } else if (w < 1024) {
      expect(b, Breakpoint.medium);
      expect(b.columns, 2);
    } else {
      expect(b, Breakpoint.expanded);
      expect(b.columns, 3);
    }
    expect(b.mapBesideList, w >= 1024);
    expect(Breakpoint.maxContentWidth, 1280);
    expect(content <= 1280, isTrue);
  });

  // Feature: flutter-web-client, Property 2: Breakpoint layout
  // **Validates: Requirements 3.1, 3.2, 3.3**
  test('boundary widths', () {
    expect(Breakpoint.of(599.9), Breakpoint.compact);
    expect(Breakpoint.of(600), Breakpoint.medium);
    expect(Breakpoint.of(1023.9), Breakpoint.medium);
    expect(Breakpoint.of(1024), Breakpoint.expanded);
  });
}
