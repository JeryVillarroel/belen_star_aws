import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/settings/presentation/theme_switch.dart';
import 'package:belen_star/l10n/app_localizations.dart';

Future<SettingsCubit> pump(
  WidgetTester tester, {
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode mode = ThemeMode.light,
  Brightness platform = Brightness.light,
  InMemoryKeyValueStore? store,
}) async {
  final cubit = SettingsCubit(store ?? InMemoryKeyValueStore());
  cubit.emit(SettingsState(themeMode: mode, locale: locale));
  tester.platformDispatcher.platformBrightnessTestValue = platform;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(cubit.close);
  await tester.pumpWidget(
    BlocProvider.value(
      value: cubit,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Center(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return cubit;
}

Set<ThemeMode> selected(WidgetTester tester) =>
    tester
        .widget<SegmentedButton<ThemeMode>>(
          find.byType(SegmentedButton<ThemeMode>),
        )
        .selected;

void main() {
  group('selectedThemeOption', () {
    test('maps explicit modes', () {
      expect(selectedThemeOption(ThemeMode.light, Brightness.dark),
          ThemeMode.light);
      expect(selectedThemeOption(ThemeMode.dark, Brightness.light),
          ThemeMode.dark);
    });

    test('system follows platform brightness', () {
      expect(selectedThemeOption(ThemeMode.system, Brightness.dark),
          ThemeMode.dark);
      expect(selectedThemeOption(ThemeMode.system, Brightness.light),
          ThemeMode.light);
    });
  });

  group('ThemeSwitch', () {
    for (final entry in {
      const Locale('en'): ['Light', 'Dark'],
      const Locale('es'): ['Claro', 'Oscuro'],
    }.entries) {
      testWidgets('shows exactly two options in ${entry.key}', (tester) async {
        await pump(tester, child: const ThemeSwitch(), locale: entry.key);
        final l10n = await AppLocalizations.delegate.load(entry.key);
        expect(l10n.themeLight, entry.value[0]);
        expect(l10n.themeDark, entry.value[1]);
        expect(find.text(l10n.themeLight), findsOneWidget);
        expect(find.text(l10n.themeDark), findsOneWidget);
        expect(
          tester
              .widget<SegmentedButton<ThemeMode>>(
                find.byType(SegmentedButton<ThemeMode>),
              )
              .segments,
          hasLength(2),
        );
      });
    }

    testWidgets('marks the active mode selected', (tester) async {
      await pump(tester, child: const ThemeSwitch(), mode: ThemeMode.dark);
      expect(selected(tester), {ThemeMode.dark});
    });

    for (final b in Brightness.values) {
      testWidgets('system mode with platform $b marks matching option',
          (tester) async {
        await pump(
          tester,
          child: const ThemeSwitch(),
          mode: ThemeMode.system,
          platform: b,
        );
        expect(
          selected(tester),
          {b == Brightness.dark ? ThemeMode.dark : ThemeMode.light},
        );
      });
    }

    testWidgets('selecting an option updates state and writes bs.themeMode',
        (tester) async {
      final store = InMemoryKeyValueStore();
      final cubit = await pump(tester, child: const ThemeSwitch(), store: store);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(cubit.state.themeMode, ThemeMode.dark);
      expect(store.data['bs.themeMode'], 'dark');
      expect(selected(tester), {ThemeMode.dark});

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(cubit.state.themeMode, ThemeMode.light);
      expect(store.data['bs.themeMode'], 'light');
    });

    testWidgets('each segment is at least 48x48', (tester) async {
      await pump(tester, child: const ThemeSwitch());
      for (final label in ['Light', 'Dark']) {
        final size = tester.getSize(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(TextButton),
          ),
        );
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });
  });

  group('ThemeMenu', () {
    testWidgets('tooltip equals l10n.theme', (tester) async {
      await pump(tester, child: const ThemeMenu());
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final button = tester.widget<PopupMenuButton<ThemeMode>>(
        find.byType(PopupMenuButton<ThemeMode>),
      );
      expect(button.tooltip, l10n.theme);
    });

    testWidgets('active item is checked and selection persists',
        (tester) async {
      final store = InMemoryKeyValueStore();
      final cubit = await pump(
        tester,
        child: const ThemeMenu(),
        mode: ThemeMode.system,
        platform: Brightness.dark,
        store: store,
      );
      await tester.tap(find.byType(PopupMenuButton<ThemeMode>));
      await tester.pumpAndSettle();
      final items = tester
          .widgetList<CheckedPopupMenuItem<ThemeMode>>(
            find.byType(CheckedPopupMenuItem<ThemeMode>),
          )
          .toList();
      expect(items, hasLength(2));
      expect(items.firstWhere((i) => i.value == ThemeMode.dark).checked, true);
      expect(items.firstWhere((i) => i.value == ThemeMode.light).checked, false);

      await tester.tap(find.byType(CheckedPopupMenuItem<ThemeMode>).first);
      await tester.pumpAndSettle();
      expect(cubit.state.themeMode, ThemeMode.light);
      expect(store.data['bs.themeMode'], 'light');
    });
  });
}
