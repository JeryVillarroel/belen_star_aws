import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/core/theme/theme_mode_codec.dart';

/// Theme mode and locale preferences, persisted in a [KeyValueStore].
class SettingsState extends Equatable {
  const SettingsState({
    this.themeMode = SettingsCubit.defaultThemeMode,
    this.locale = SettingsCubit.defaultLocale,
  });

  final ThemeMode themeMode;
  final Locale locale;

  SettingsState copyWith({ThemeMode? themeMode, Locale? locale}) =>
      SettingsState(
        themeMode: themeMode ?? this.themeMode,
        locale: locale ?? this.locale,
      );

  @override
  List<Object?> get props => [themeMode, locale];
}

class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(this._store) : super(const SettingsState());

  static const String themeModeKey = 'bs.themeMode';
  static const String localeKey = 'bs.locale';
  static const Locale defaultLocale = Locale('en');
  static const ThemeMode defaultThemeMode = ThemeMode.light;
  static const List<Locale> supportedLocales = [Locale('es'), Locale('en')];

  final KeyValueStore _store;

  /// Decodes a stored language code; unknown values fall back to `en`.
  static Locale decodeLocale(String? value) {
    for (final l in supportedLocales) {
      if (l.languageCode == value) return l;
    }
    return defaultLocale;
  }

  /// Loads persisted preferences. Storage errors keep the defaults.
  Future<void> load() async {
    try {
      final mode = ThemeModeCodec.decode(await _store.read(themeModeKey));
      final locale = decodeLocale(await _store.read(localeKey));
      emit(SettingsState(themeMode: mode, locale: locale));
    } catch (_) {
      // Keep defaults.
    }
  }

  Future<void> themeModeChanged(ThemeMode mode) async {
    emit(state.copyWith(themeMode: mode));
    try {
      await _store.write(themeModeKey, ThemeModeCodec.encode(mode));
    } catch (_) {}
  }

  Future<void> localeChanged(Locale locale) async {
    final next = decodeLocale(locale.languageCode);
    emit(state.copyWith(locale: next));
    try {
      await _store.write(localeKey, next.languageCode);
    } catch (_) {}
  }
}
