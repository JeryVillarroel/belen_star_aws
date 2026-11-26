import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/theme/app_theme.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Validates: Requirement 2.6 (WCAG AA contrast >= 4.5 for body text).
  final themes = {'light': AppTheme.light(), 'dark': AppTheme.dark()};

  for (final entry in themes.entries) {
    final s = entry.value.colorScheme;
    final pairs = <String, List<Color>>{
      'onSurface/surface': [s.onSurface, s.surface],
      'onSurface/surfaceContainerHighest': [
        s.onSurface,
        s.surfaceContainerHighest
      ],
      'onPrimary/primary': [s.onPrimary, s.primary],
      'onSecondary/secondary (filled button)': [s.onSecondary, s.secondary],
      'onError/error': [s.onError, s.error],
    };
    for (final p in pairs.entries) {
      test('${entry.key}: ${p.key} contrast >= 4.5', () {
        expect(_ratio(p.value[0], p.value[1]), greaterThanOrEqualTo(4.5));
      });
    }
  }
}
