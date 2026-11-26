import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

void main() {
  // Feature: missing-persons-carousel-home, Property 4: Selecting an item
  // navigates to that item's own detail path
  // **Validates: Requirements 6.1**
  // 100 iterations of generated (case list, tapped index) pairs from a fixed
  // seed; each pumps a real GoRouter and taps the carousel item.
  testWidgets(
      'Feature: missing-persons-carousel-home, Property 4: tapping the item at '
      'index i navigates to /cases/public/{caseId of i}', (tester) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final rnd = Random(4);
    for (var run = 0; run < 100; run++) {
      final n = 1 + rnd.nextInt(8);
      final cases = <PublicCase>[
        for (var k = 0; k < n; k++)
          PublicCase(
            caseId: 'c${run}_${k}_${rnd.nextInt(100000)}',
            fullName: 'Persona $k',
          ),
      ];
      final index = rnd.nextInt(n);
      final expected = '/cases/public/${cases[index].caseId}';

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: PortalCarouselView(
                cases: cases,
                onSelect: (c) => context.go('/cases/public/${c.caseId}'),
              ),
            ),
          ),
          GoRoute(
            path: '/cases/public/:id',
            builder: (context, state) => Scaffold(
              body: Text('detail ${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ));
      await tester.pumpAndSettle();

      final item = find.byKey(ValueKey<String>(cases[index].caseId));
      if (index > 0) {
        await tester.dragUntilVisible(
          item,
          find.byKey(const Key('portal-carousel')),
          const Offset(-200, 0),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(item);
      await tester.pumpAndSettle();

      expect(
        router.routeInformationProvider.value.uri.path,
        expected,
        reason: 'run $run, n=$n, index=$index',
      );
      router.dispose();
    }
  });
}
