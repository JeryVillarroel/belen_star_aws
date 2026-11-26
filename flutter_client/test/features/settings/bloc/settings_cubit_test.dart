import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingStore implements KeyValueStore {
  @override
  Future<String?> read(String key) async => throw Exception('read failed');

  @override
  Future<void> write(String key, String value) async =>
      throw Exception('write failed');

  @override
  Future<void> remove(String key) async => throw Exception('remove failed');
}

void main() {
  // Validates: Requirements 13.4, 13.5, 14.10, 14.11, 14.12, 10.4, 10.5, 10.6
  group('SettingsCubit defaults', () {
    test('empty store loads English and Light', () async {
      final cubit = SettingsCubit(InMemoryKeyValueStore());
      await cubit.load();
      expect(cubit.state.locale, const Locale('en'));
      expect(cubit.state.themeMode, ThemeMode.light);
      await cubit.close();
    });

    test('unsupported bs.locale falls back to English', () async {
      final cubit = SettingsCubit(
        InMemoryKeyValueStore({SettingsCubit.localeKey: 'fr'}),
      );
      await cubit.load();
      expect(cubit.state.locale, const Locale('en'));
      await cubit.close();
    });

    test('supported bs.locale is kept', () async {
      final cubit = SettingsCubit(
        InMemoryKeyValueStore({SettingsCubit.localeKey: 'es'}),
      );
      await cubit.load();
      expect(cubit.state.locale, const Locale('es'));
      await cubit.close();
    });

    test('themeModeChanged writes bs.themeMode and load reads it back',
        () async {
      final store = InMemoryKeyValueStore();
      final cubit = SettingsCubit(store);
      await cubit.themeModeChanged(ThemeMode.dark);
      expect(store.data['bs.themeMode'], 'dark');
      await cubit.close();

      final reloaded = SettingsCubit(store);
      await reloaded.load();
      expect(reloaded.state.themeMode, ThemeMode.dark);
      await reloaded.close();
    });

    test('failing store read keeps the current state', () async {
      final cubit = SettingsCubit(_FailingStore());
      await cubit.load();
      expect(cubit.state, const SettingsState());
      expect(cubit.state.locale, const Locale('en'));
      expect(cubit.state.themeMode, ThemeMode.light);
      await cubit.close();
    });

    test('failing store write keeps the new in-memory state', () async {
      final cubit = SettingsCubit(_FailingStore());
      await cubit.themeModeChanged(ThemeMode.dark);
      expect(cubit.state.themeMode, ThemeMode.dark);
      await cubit.localeChanged(const Locale('es'));
      expect(cubit.state.locale, const Locale('es'));
      await cubit.close();
    });
  });
}
