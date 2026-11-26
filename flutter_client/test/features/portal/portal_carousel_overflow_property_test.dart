import 'dart:math';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect;

const List<String> _statuses = <String>['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];

T _draw<T>(Generator<T> g, Random r) => g(r, 20).value;

/// Long unbroken or spaced text of random length.
String _longText(Random r, String prefix) {
  final String word = '$prefix${_draw(any.lowercaseLetters, r)}';
  final int n = 1 + r.nextInt(60);
  final String sep = r.nextBool() ? ' ' : '';
  return List<String>.filled(n, word).join(sep);
}

void main() {
  // Feature: missing-persons-carousel-home, Property 6: No layout overflow across text scale and content length
  // **Validates: Requirements 2.8, 9.3**
  testWidgets(
      'Feature: missing-persons-carousel-home, Property 6: no layout overflow across text scale and content length',
      (WidgetTester tester) async {
    final Random r = Random(6);
    for (int i = 0; i < 100; i++) {
      final double scale = 1.0 + r.nextDouble() * 0.5;
      final double width = 320 + r.nextInt(900).toDouble();
      final double itemExtent = portalCarouselExtents(width, reduced: false).shrinkExtent;
      final PublicCase c = PublicCase(
        caseId: 'c$i',
        fullName: _longText(r, 'Nombre'),
        age: r.nextBool() ? r.nextInt(121) : null,
        lastSeenAt: r.nextBool() ? DateTime.utc(2000 + r.nextInt(40), 1 + r.nextInt(12), 1 + r.nextInt(28)) : null,
        lastSeenAddress: r.nextBool() ? _longText(r, 'Calle') : null,
        status: _statuses[r.nextInt(_statuses.length)],
      );
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: itemExtent,
                height: kPortalCarouselHeight,
                child: PortalCarouselItem(key: ValueKey<int>(i), item: c),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull, reason: 'iteration $i scale=$scale extent=$itemExtent');
    }
  });
}
