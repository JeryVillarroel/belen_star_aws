import 'package:flutter/material.dart';

/// Encodes [ThemeMode] as `light|dark|system` for local storage (Req 2.4, 2.5).
abstract final class ThemeModeCodec {
  static String encode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  /// Effective brightness: the explicit mode, or [platform] when system (Req 2.4, 2.5).
  static Brightness effectiveBrightness(ThemeMode mode, Brightness platform) =>
      switch (mode) {
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
        ThemeMode.system => platform,
      };

  /// Unknown, null or malformed values decode to [ThemeMode.light].
  static ThemeMode decode(String? value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
}
