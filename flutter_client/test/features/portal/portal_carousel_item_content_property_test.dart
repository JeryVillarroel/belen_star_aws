import 'dart:math';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect;

const List<String> _statuses = <String>['ACTIVO', 'EN_INVESTIGACION', 'ENCONTRADO', 'CERRADO'];

/// Draws one value from a Glados generator with a seeded [Random].
T _draw<T>(Generator<T> g, Random r) => g(r, 20).value;

/// Random PublicCase with each optional fact independently present or absent.
PublicCase _randomCase(Random r) {
  final String name = 'Zq${_draw(any.lowercaseLetters, r)}';
  final String address = 'Calle${_draw(any.lowercaseLetters, r)}${r.nextInt(999)}';
  final bool hasAge = r.nextBool();
  final bool hasDate = r.nextBool();
  final bool hasAddress = r.nextBool();
  return PublicCase(
    caseId: 'c${r.nextInt(100000)}',
    fullName: name,
    age: hasAge ? _draw(any.intInRange(0, 121), r) : null,
    lastSeenAt: hasDate
        ? DateTime.utc(2000 + r.nextInt(40), 1 + r.nextInt(12), 1 + r.nextInt(28), r.nextInt(24), r.nextInt(60))
        : null,
    lastSeenAddress: hasAddress ? address : null,
    status: _statuses[r.nextInt(_statuses.length)],
  );
}

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SizedBox(width: 400, height: 900, child: child)),
    );

void main() {
  // Feature: missing-persons-carousel-home, Property 3: Carousel_Item renders every present fact
  // **Validates: Requirements 2.3, 2.4, 2.5, 2.6, 2.7**
  testWidgets('Feature: missing-persons-carousel-home, Property 3: item renders every present fact',
      (WidgetTester tester) async {
    final Random r = Random(3);
    for (int i = 0; i < 100; i++) {
      final PublicCase c = _randomCase(r);
      await tester.pumpWidget(_host(PortalCarouselItem(key: ValueKey<int>(i), item: c)));
      final AppLocalizations l10n = AppLocalizations.of(tester.element(find.byType(PortalCarouselItem)))!;

      expect(find.text(c.fullName), findsOneWidget, reason: 'iteration $i name');
      expect(find.text(portalStatusLabel(l10n, c.status)), findsOneWidget, reason: 'iteration $i status');

      if (c.age != null) {
        expect(find.text(l10n.portalAgeYears(c.age!)), findsOneWidget, reason: 'iteration $i age');
      } else {
        expect(find.textContaining('years old'), findsNothing, reason: 'iteration $i age absent');
      }
      if (c.lastSeenAt != null) {
        expect(find.text(l10n.portalLastSeenOn(formatLocalTime(c.lastSeenAt!))), findsOneWidget,
            reason: 'iteration $i date');
      } else {
        expect(find.textContaining('Last seen:'), findsNothing, reason: 'iteration $i date absent');
      }
      if (c.lastSeenAddress != null) {
        expect(find.text(l10n.portalLastSeenAt(c.lastSeenAddress!)), findsOneWidget,
            reason: 'iteration $i address');
      } else {
        expect(find.textContaining('Place:'), findsNothing, reason: 'iteration $i address absent');
      }
    }
  });
}
