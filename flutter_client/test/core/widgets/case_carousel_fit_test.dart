import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

// Feature: home-profile-carousel, card fit inside the fixed carousel height.
// **Validates: Requirements 14.1, 14.2, 14.3, 14.4, 14.5, 14.6**

List<PublicCase> _cases() => <PublicCase>[
      for (int i = 0; i < 3; i++)
        PublicCase(
          caseId: 'c$i',
          fullName: 'Maria Fernanda Lopez $i',
          age: 30 + i,
          status: 'EN_INVESTIGACION',
          lastSeenAt: DateTime.utc(2024, 5, 1, 10),
          lastSeenAddress: 'Avenida Siempre Viva 742, Springfield, Ciudad de Mexico',
        ),
    ];

Widget _app(double textScale) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(body: PortalCarouselView(cases: _cases(), onSelect: (_) {})),
    );

void main() {
  for (final double scale in <double>[1.0, 1.5]) {
    testWidgets('card facts are visible and clear of the photo at 1280 px, text scale $scale', (t) async {
      t.view.physicalSize = const Size(1280, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      await t.pumpWidget(_app(scale));
      await t.pump();

      final Rect carousel = t.getRect(find.byKey(const Key('portal-carousel')));
      expect(carousel.height, kPortalCarouselHeight);

      final Finder items = find.byType(PortalCarouselItem);
      expect(items, findsWidgets);
      final Finder first = items.first;
      final Rect item = t.getRect(first);
      final Finder photoFinder = find.descendant(of: first, matching: find.byType(CasePhoto));
      final Finder factsFinder = find.descendant(of: first, matching: find.byType(CaseFacts));
      final Rect photo = t.getRect(photoFinder);
      final Rect facts = t.getRect(factsFinder);

      // Photo rule: BoxFit.contain, height min(width * 0.75, 200).
      final CasePhoto photoWidget = t.widget(photoFinder);
      expect(photoWidget.fit, BoxFit.contain);
      expect(photoWidget.height, math.min(photo.width * kPortalPhotoAspect, kPortalPhotoMaxHeight));
      expect(photo.height, photoWidget.height);

      // Facts are not covered by the photo.
      expect(photo.overlaps(facts), isFalse, reason: 'photo $photo overlaps facts $facts');

      // Facts content is fully inside the item and the fixed carousel height.
      final Finder name = find.descendant(of: first, matching: find.text('Maria Fernanda Lopez 0'));
      final Finder age = find.descendant(of: first, matching: find.textContaining('30'));
      final Finder status = find.descendant(of: first, matching: find.byType(StatusBadge));
      for (final Finder f in <Finder>[name, age, status]) {
        expect(f, findsOneWidget);
        final Rect r = t.getRect(f);
        expect(r.bottom, lessThanOrEqualTo(item.bottom + 0.5), reason: 'clipped by item: $r vs $item');
        expect(r.bottom, lessThanOrEqualTo(carousel.bottom + 0.5), reason: 'clipped by carousel: $r');
        expect(r.top, greaterThanOrEqualTo(photo.bottom - 0.5));
      }
      expect(t.takeException(), isNull);
    });
  }
}
