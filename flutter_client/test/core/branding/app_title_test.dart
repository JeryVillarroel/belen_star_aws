import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/branding/app_title.dart';
import 'package:belen_star/l10n/app_localizations.dart';

void main() {
  Future<String?> titleFor(WidgetTester tester, Locale locale) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        onGenerateTitle: appTitleGenerator,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    return tester.widget<Title>(find.byType(Title)).title;
  }

  testWidgets('title is "Estrella de Belén" in Spanish', (tester) async {
    expect(await titleFor(tester, const Locale('es')), 'Estrella de Belén');
  });

  testWidgets('title is "Belen Star" in English', (tester) async {
    expect(await titleFor(tester, const Locale('en')), 'Belen Star');
  });
}
