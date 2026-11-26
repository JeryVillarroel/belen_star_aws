import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/branding/app_name_sync.dart';
import 'package:belen_star/core/branding/app_title.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

// Validates: Requirements 21.3, 21.6, 21.7, 21.11
void main() {
  testWidgets(
      'language switch updates AppLogo name and browser metadata within 300 ms '
      'without rebuilding the app', (tester) async {
    final cubit = SettingsCubit(InMemoryKeyValueStore());
    final meta = FakeBrowserMetadata();
    var rootBuilds = 0;

    await tester.pumpWidget(
      Builder(builder: (context) {
        rootBuilds++;
        return BlocProvider.value(
          value: cubit,
          child: BlocBuilder<SettingsCubit, SettingsState>(
            buildWhen: (a, b) => a.locale != b.locale,
            builder: (context, s) => MaterialApp(
              locale: s.locale,
              onGenerateTitle: appTitleGenerator,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) =>
                  AppNameSync(metadata: meta, child: child!),
              home: const Scaffold(body: AppLogo()),
            ),
          ),
        );
      }),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Belen Star'), findsOneWidget);
    expect(meta.last, 'Belen Star');

    final buildsBefore = rootBuilds;
    meta.calls.clear();

    await cubit.localeChanged(const Locale('es'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Estrella de Belén'), findsOneWidget);
    expect(find.text('Belen Star'), findsNothing);
    expect(meta.calls, ['Estrella de Belén']);
    expect(rootBuilds, buildsBefore, reason: 'app root must not be rebuilt');

    await cubit.localeChanged(const Locale('en'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Belen Star'), findsOneWidget);
    expect(meta.last, 'Belen Star');

    await cubit.close();
  });
}
