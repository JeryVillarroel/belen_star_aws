import 'dart:math';

import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Feature: flutter-ui-ux-redesign, Property 2: InfoFooter shows all eleven links without overflow at any width or text scale
  // **Validates: Requirements 5.23, 5.24, 5.28**
  testWidgets(
      'Feature: flutter-ui-ux-redesign, Property 2: InfoFooter shows all eleven links without overflow at any width or text scale',
      (WidgetTester tester) async {
    final Random r = Random(2);
    addTearDown(tester.view.reset);
    for (int i = 0; i < 100; i++) {
      final double width = 320 + r.nextDouble() * (2560 - 320);
      final double scale = 1.0 + r.nextDouble();
      final bool dark = r.nextBool();
      final String lang = r.nextBool() ? 'es' : 'en';
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        // Bounded height so the footer's inner scroll view is exercised.
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(height: 160, child: InfoFooter()),
          ),
        ),
      ));
      final String reason = 'iteration $i width=$width scale=$scale dark=$dark lang=$lang';
      expect(tester.takeException(), isNull, reason: reason);
      for (final k in infoRouteKinds) {
        final Finder link = find.byKey(Key('info-footer-${k.name}'));
        expect(link, findsOneWidget, reason: '$reason link=${k.name}');
        await tester.ensureVisible(link);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$reason link=${k.name}');
      }
    }
  });
}
