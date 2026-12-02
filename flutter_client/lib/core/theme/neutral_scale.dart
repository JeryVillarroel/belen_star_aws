import 'dart:math' as math;
import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart';

import 'brand_colors.dart';

/// WCAG 2.x contrast ratio between two opaque colors.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Nudges [fg] toward black or white until it reaches [min] contrast against
/// [bg]. Returns [fg] unchanged when it already passes. Only pass derived
/// tones; `BrandColors` constants must never be adjusted.
Color ensureContrast(Color fg, Color bg, {double min = 4.5}) {
  if (contrastRatio(fg, bg) >= min) return fg;
  final target = bg.computeLuminance() > 0.5
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);
  for (var i = 1; i <= 20; i++) {
    final candidate = Color.lerp(fg, target, i / 20)!;
    if (contrastRatio(candidate, bg) >= min) return candidate;
  }
  return target;
}

/// Neutral tones derived from existing `BrandColors` neutrals, per brightness.
abstract final class NeutralScale {
  static bool _dark(Brightness b) => b == Brightness.dark;

  static Color _text(Brightness b) =>
      _dark(b) ? BrandColors.darkText : BrandColors.lightText;

  static Color _surface(Brightness b) =>
      _dark(b) ? BrandColors.darkSurface : BrandColors.lightSurface;

  static Color _background(Brightness b) =>
      _dark(b) ? BrandColors.deepNightBlue : BrandColors.lightBackground;

  /// Hairline border (cards, app bar bottom edge).
  static Color border(Brightness b) =>
      Color.lerp(_surface(b), _text(b), _dark(b) ? 0.16 : 0.14)!;

  /// Divider, softer than [border].
  static Color divider(Brightness b) =>
      Color.lerp(_surface(b), _text(b), _dark(b) ? 0.10 : 0.09)!;

  /// Opaque secondary text, at least 4.5:1 on both the page background and
  /// the surface.
  static Color secondaryText(Brightness b) {
    var tone = Color.lerp(_background(b), _text(b), 0.72)!;
    tone = _ensure(tone, _background(b));
    return _ensure(tone, _surface(b));
  }

  /// Same as the top-level [ensureContrast].
  static Color ensureContrast(Color fg, Color bg, {double min = 4.5}) =>
      _ensure(fg, bg, min: min);
}

Color _ensure(Color fg, Color bg, {double min = 4.5}) =>
    ensureContrast(fg, bg, min: min);
