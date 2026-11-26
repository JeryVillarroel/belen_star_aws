import 'dart:math';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PublicCase _randomCase(Random r, int i) => PublicCase(
      caseId: 'case-$i',
      fullName: 'Persona ${r.nextInt(100000)}',
      age: r.nextBool() ? r.nextInt(100) : null,
      photoUrl: null,
      lastSeenAddress: r.nextBool() ? 'Calle ${r.nextInt(500)}' : null,
      status: const <String?>['ACTIVO', 'EN_INVESTIGACION', null][r.nextInt(3)],
      lastSeenAt: r.nextBool() ? DateTime.utc(2024, 1 + r.nextInt(12), 1 + r.nextInt(28)) : null,
    );

void main() {
  // Feature: missing-persons-carousel-home, Property 1: Carousel item count matches the returned case list
  // **Validates: Requirements 3.5**
  testWidgets(
    'Feature: missing-persons-carousel-home, Property 1: item count equals case list length (100 runs)',
    (t) async {
      t.view.physicalSize = const Size(2400, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final Random random = Random(20260101);
      for (int run = 0; run < 100; run++) {
        final int n = run == 0 ? 1 : random.nextInt(31) + (run == 1 ? 0 : 1);
        final List<PublicCase> cases = <PublicCase>[
          for (int i = 0; i < n; i++) _randomCase(random, i),
        ];
        await t.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: PortalCarouselView(key: ValueKey<int>(run), cases: cases, onSelect: (_) {}),
          ),
        ));
        await t.pump();

        final CarouselView view = t.widget<CarouselView>(find.byKey(const Key('portal-carousel')));
        final List<Widget> children = view.children;
        expect(children.length, cases.length, reason: 'run $run, n=$n');
        expect(children.whereType<PortalCarouselItem>().length, cases.length);

        // CarouselView builds lazily: with a wide surface at least the first
        // item is built and never more than the list length.
        final int built = find.byType(PortalCarouselItem).evaluate().length;
        expect(built, inInclusiveRange(n == 0 ? 0 : 1, n), reason: 'run $run, n=$n');
      }
    },
  );
}
