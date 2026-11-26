import 'dart:math';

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
import 'package:glados/glados.dart' as g;

const _names = {'es': 'Estrella de Belén', 'en': 'Belen Star'};

Widget _app(SettingsCubit cubit, BrowserMetadata meta) => BlocProvider.value(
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

void main() {
  // Example assertions of the exact strings per language (Req 21.14).
  test('exact application name per language', () {
    expect(lookupAppLocalizations(const Locale('es')).appName,
        'Estrella de Belén');
    expect(lookupAppLocalizations(const Locale('en')).appName, 'Belen Star');
    expect(logoSemanticLabel(lookupAppLocalizations(const Locale('es'))),
        'Estrella de Belén');
    expect(logoSemanticLabel(lookupAppLocalizations(const Locale('en'))),
        'Belen Star');
  });

  // Feature: flutter-web-client, Property 43: Application name follows the language
  // **Validates: Requirements 21.1, 21.2, 21.4, 21.5, 21.8, 21.9, 21.10, 21.13, 21.14**
  // Pure part: 100 runs over generated language indexes.
  g.Glados(g.any.intInRange(0, 2), g.ExploreConfig(numRuns: 100)).test(
      'appName and logo semantic label equal the name of the language',
      (i) {
    final code = i == 0 ? 'es' : 'en';
    final l10n = lookupAppLocalizations(Locale(code));
    expect(l10n.appName, _names[code]);
    expect(logoSemanticLabel(l10n), _names[code]);
  });

  // Feature: flutter-web-client, Property 43: Application name follows the language
  // **Validates: Requirements 21.1, 21.2, 21.4, 21.5, 21.8, 21.9, 21.10, 21.13, 21.14**
  // Widget part: pumping per case is slow, so 40 generated sequences
  // (length 1..8 over {es, en}) from a fixed seed.
  testWidgets('title, metadata, logo text and semantics follow the language '
      'for generated locale sequences', (tester) async {
    final rnd = Random(43);
    for (var n = 0; n < 40; n++) {
      final seq = List.generate(
          1 + rnd.nextInt(8), (_) => rnd.nextBool() ? 'es' : 'en');
      final cubit = SettingsCubit(InMemoryKeyValueStore());
      final meta = FakeBrowserMetadata();
      await tester.pumpWidget(_app(cubit, meta));
      await tester.pump();
      await tester.pump();
      expect(meta.last, _names['en']);

      for (final code in seq) {
        await cubit.localeChanged(Locale(code));
        await tester.pump(const Duration(milliseconds: 300));
        final name = _names[code]!;
        final other = _names[code == 'es' ? 'en' : 'es']!;
        expect(tester.widget<Title>(find.byType(Title)).title, name,
            reason: 'seq=$seq');
        expect(meta.last, name, reason: 'seq=$seq');
        expect(meta.calls.every(_names.values.contains), isTrue);
        expect(find.text(name), findsOneWidget);
        expect(find.text(other), findsNothing);
        expect(
            find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.label == name),
            findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await cubit.close();
    }
  });
}
