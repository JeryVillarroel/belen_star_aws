import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect, group, test, setUp, tearDown;

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  // Feature: missing-persons-carousel-home, Property 2: Carousel order preserves API order
  // **Validates: Requirements 4.1, 4.4**
  testWidgets(
    'Feature: missing-persons-carousel-home, Property 2: items appear in API order',
    (t) async {
      t.view.physicalSize = const Size(1000, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      // Glados generator of lists of ints; each int seeds one case's name/age.
      final Generator<List<int>> gen = any.list(any.intInRange(0, 1000));
      final Random random = Random(20260101);

      for (int run = 0; run < 100; run++) {
        final List<int> seeds = gen(random, 2 + run % 7).value;
        final List<PublicCase> cases = <PublicCase>[
          for (int i = 0; i < seeds.length; i++)
            PublicCase(
              caseId: 'case-$i-${seeds[i]}',
              fullName: 'Name ${seeds[i]}',
              age: seeds[i] % 2 == 0 ? seeds[i] % 90 : null,
            ),
        ];
        // Reverse the id order sometimes so the list is not trivially sorted.
        if (run.isOdd) cases.shuffle(random);
        final List<String> expected = cases.map((c) => c.caseId).toList();

        // Dispose the previous carousel so scroll offset does not carry over.
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(_app(PortalCarouselView(cases: cases, onSelect: (_) {})));
        await t.pump();

        // CarouselView builds lazily: scroll across the whole list and record
        // the order in which each item first becomes visible (left to right).
        final List<String> seen = <String>[];
        void record() {
          final List<Element> els = find.byType(PortalCarouselItem).evaluate().toList();
          final List<(double, String)> frame = <(double, String)>[
            for (final Element e in els)
              (
                t.getTopLeft(find.byWidget(e.widget)).dx,
                (e.widget as PortalCarouselItem).item.caseId,
              ),
          ]..sort((a, b) => a.$1.compareTo(b.$1));
          for (final (double, String) f in frame) {
            if (!seen.contains(f.$2)) seen.add(f.$2);
          }
        }

        record();
        for (int s = 0; s < cases.length + 1 && seen.length < cases.length; s++) {
          await t.drag(find.byKey(const Key('portal-carousel')), const Offset(-400, 0));
          await t.pumpAndSettle();
          record();
        }

        expect(seen, expected, reason: 'run $run');
      }
    },
  );
}
