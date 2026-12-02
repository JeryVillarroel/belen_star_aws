import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/pump_in_themes.dart';

/// InfoFooter layout at compact, medium and expanded widths in both themes
/// (Req 5.31, 5.32, 1.8).
void main() {
  for (final width in [360.0, 768.0, 1280.0]) {
    late GoRouter router;

    testInBothThemes(
      'InfoFooter @${width.toInt()}px',
      () {
        router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const SizedBox()),
            for (final k in infoRouteKinds)
              GoRoute(path: routeTemplates[k]!, builder: (_, _) => const SizedBox()),
          ],
        );
        addTearDown(() => router.dispose());
        // Align lets the footer take its natural height so that vertical
        // centering of the content can be measured.
        return InheritedGoRouter(
          goRouter: router,
          child: const Align(
            alignment: Alignment.topLeft,
            child: InfoFooter(),
          ),
        );
      },
      size: Size(width, 900),
      verify: (tester, theme) async {
        final footerRect = tester.getRect(find.byType(InfoFooter));
        expect(footerRect.width, closeTo(width, 0.5));

        // Top border: 1 px hairline, only on top.
        final decorated = tester.widget<DecoratedBox>(find
            .descendant(
              of: find.byType(InfoFooter),
              matching: find.byType(DecoratedBox),
            )
            .first);
        final border = (decorated.decoration as BoxDecoration).border! as Border;
        final tokens =
            Theme.of(tester.element(find.byType(InfoFooter)))
                .extension<AppTokens>()!;
        expect(border.top.width, 1.0);
        expect(border.top.color, tokens.hairlineBorder);
        expect(border.bottom.style, BorderStyle.none);
        expect(border.left.style, BorderStyle.none);
        expect(border.right.style, BorderStyle.none);

        // Eleven keyed links in the original order.
        final keys = [
          for (final k in infoRouteKinds) find.byKey(Key('info-footer-${k.name}')),
        ];
        for (final f in keys) {
          expect(f, findsOneWidget);
        }

        // Link row (heading + links) is centered in the footer within 1 px.
        var row = tester.getRect(find.byType(Wrap));
        // Use the union of children, not the Wrap box, which may be wider.
        Rect? union;
        for (final f in [
          find.descendant(of: find.byType(Wrap), matching: find.byType(Padding)).first,
          ...keys,
        ]) {
          final r = tester.getRect(f);
          union = union == null ? r : union.expandToInclude(r);
        }
        row = union!;
        // Every wrapped run is centered, so check the widest run's bounds
        // against the footer center horizontally, and the block vertically.
        expect((row.center.dx - footerRect.center.dx).abs(), lessThanOrEqualTo(1),
            reason: 'horizontal: row ${row.center} footer ${footerRect.center}');
        // Vertical: footer has 8 px padding top/bottom plus a 1 px border on top.
        final top = row.top - footerRect.top;
        final bottom = footerRect.bottom - row.bottom;
        expect((top - 1 - bottom).abs(), lessThanOrEqualTo(1),
            reason: 'top $top bottom $bottom');

        // Every link is tappable and navigates to its route.
        for (var i = 0; i < infoRouteKinds.length; i++) {
          final k = infoRouteKinds[i];
          final button = tester.widget<TextButton>(keys[i]);
          expect(button.onPressed, isNotNull, reason: k.name);
          await tester.tap(keys[i]);
          await tester.pumpAndSettle();
          expect(
            router.routeInformationProvider.value.uri.path,
            routeTemplates[k],
            reason: k.name,
          );
          router.go('/');
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
