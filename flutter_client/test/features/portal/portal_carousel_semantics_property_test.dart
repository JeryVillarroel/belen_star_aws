import 'dart:math';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect;

const List<String> _statuses = <String>['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];

/// Draws one value from a Glados generator with a seeded [Random].
T _draw<T>(Generator<T> g, Random r) => g(r, 20).value;

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SizedBox(width: 400, height: 900, child: child)),
    );

void main() {
  // Feature: missing-persons-carousel-home, Property 5: Carousel_Item semantic label matches the case's full name
  // **Validates: Requirements 8.2**
  testWidgets('Feature: missing-persons-carousel-home, Property 5: semantic label equals full name',
      (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Random r = Random(5);
    for (int i = 0; i < 100; i++) {
      // Non-empty by construction (fixed prefix); optional second word.
      final String name = 'Zq${_draw(any.lowercaseLetters, r)}'
          '${r.nextBool() ? ' ${_draw(any.lowercaseLetters, r)}' : ''}';
      final PublicCase c = PublicCase(
        caseId: 'c$i',
        fullName: name,
        status: _statuses[r.nextInt(_statuses.length)],
      );
      await tester.pumpWidget(_host(PortalCarouselItem(key: ValueKey<int>(i), item: c)));

      final SemanticsNode node = tester.getSemantics(find.byType(PortalCarouselItem));
      expect(node.label, c.fullName, reason: 'iteration $i');
    }
    handle.dispose();
  });
}
