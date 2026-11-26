import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

List<PublicCase> _cases([int n = 5]) => <PublicCase>[
      for (int i = 0; i < n; i++) PublicCase(caseId: 'c$i', fullName: 'Name $i', age: 20 + i),
    ];

Widget _app(Widget child, {bool disableAnimations = false}) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
        child: w!,
      ),
      home: Scaffold(body: child),
    );

void _size(WidgetTester t, double w) {
  t.view.physicalSize = Size(w, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  // Feature: missing-persons-carousel-home, accessibility and responsive behavior
  // **Validates: Requirements 8.1, 8.3, 8.4, 8.5, 9.1, 9.2, 9.4**
  testWidgets('container exposes the carousel semantics label', (t) async {
    _size(t, 1000);
    final SemanticsHandle h = t.ensureSemantics();
    await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
    await t.pump();
    expect(find.bySemanticsLabel('Featured cases'), findsOneWidget);
    h.dispose();
  });

  for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.space,
  ]) {
    testWidgets('${key.keyLabel.isEmpty ? 'Space' : key.keyLabel} activates a focused item', (t) async {
      _size(t, 1000);
      final List<String> selected = <String>[];
      await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (c) => selected.add(c.caseId))));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(key);
      await t.pump();
      expect(selected, <String>['c0']);
    });
  }

  testWidgets('reduced motion gives equal itemExtent and shrinkExtent', (t) async {
    for (final double w in <double>[400, 1000]) {
      final e = portalCarouselExtents(w, reduced: true);
      expect(e.shrinkExtent, e.itemExtent);
      final n = portalCarouselExtents(w, reduced: false);
      expect(n.shrinkExtent, lessThan(n.itemExtent));
    }
    _size(t, 1000);
    await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {}), disableAnimations: true));
    await t.pump();
    final CarouselView cv = t.widget(find.byKey(const Key('portal-carousel')));
    expect(cv.shrinkExtent, cv.itemExtent);
  });

  // Feature: portal-country-filter-autoplay, Auto_Advance
  // **Validates: Requirements 3.1, 3.3, 3.7, 11.7**
  group('auto-advance', () {
    const Duration interval = Duration(seconds: 5);
    const Duration settle = Duration(seconds: 1);
    final double itemExtent = portalCarouselExtents(1000, reduced: false).itemExtent;

    double pixels(WidgetTester t) =>
        t.state<ScrollableState>(find.descendant(of: find.byKey(const Key('portal-carousel')), matching: find.byType(Scrollable)).first).position.pixels;

    Future<void> tick(WidgetTester t) async {
      await t.pump(interval);
      await t.pump(settle);
    }

    testWidgets('advances one item every 5 seconds', (t) async {
      _size(t, 1000);
      await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
      await t.pump();
      expect(pixels(t), 0);
      await t.pump(const Duration(seconds: 4));
      expect(pixels(t), 0);
      await t.pump(const Duration(seconds: 1));
      await t.pump(settle);
      expect(pixels(t), closeTo(itemExtent, 1));
      await tick(t);
      expect(pixels(t), closeTo(itemExtent * 2, 1));
    });

    testWidgets('loops back to the first item after the last', (t) async {
      _size(t, 1000);
      final int n = 3;
      await t.pumpWidget(_app(PortalCarouselView(cases: _cases(n), onSelect: (_) {})));
      await t.pump();
      for (int i = 0; i < n - 1; i++) {
        await tick(t);
      }
      // The last item cannot reach the start edge: scrolling stops at the
      // end of the scroll range (n items minus the 1000px viewport).
      expect(pixels(t), closeTo(itemExtent * n - 1000, 1));
      await tick(t);
      expect(pixels(t), closeTo(0, 1));
    });

    testWidgets('does not advance with reduced motion', (t) async {
      _size(t, 1000);
      await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {}), disableAnimations: true));
      await t.pump();
      await t.pump(const Duration(seconds: 30));
      await t.pump(const Duration(minutes: 2));
      expect(pixels(t), 0);
    });

    testWidgets('pauses while hovered and resumes after the pointer leaves', (t) async {
      _size(t, 1000);
      await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
      await t.pump();
      final TestGesture mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(t.getCenter(find.byKey(const Key('portal-carousel'))));
      await t.pump();
      await t.pump(const Duration(seconds: 30));
      expect(pixels(t), 0);
      await mouse.moveTo(const Offset(1, 790));
      await t.pump();
      await t.pump(const Duration(seconds: 6));
      await t.pump(settle);
      expect(pixels(t), greaterThan(0));
    });
  });
  testWidgets('wide viewport shows at least two items', (t) async {
    _size(t, 1000);
    final e = portalCarouselExtents(1000, reduced: false);
    expect(e.itemExtent, 1000 / 2 - 12);
    await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
    await t.pump();
    final int fully = find.byType(PortalCarouselItem).evaluate().where((el) {
      final Rect r = t.getRect(find.byWidget(el.widget));
      return r.left >= 0 && r.right <= 1000;
    }).length;
    expect(fully, greaterThanOrEqualTo(2));
  });

  testWidgets('narrow viewport shows one item with a peek of the next', (t) async {
    _size(t, 400);
    final e = portalCarouselExtents(400, reduced: false);
    expect(e.itemExtent, 400 * 0.85);
    await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
    await t.pump();
    final List<Rect> rects = find
        .byType(PortalCarouselItem)
        .evaluate()
        .map((el) => t.getRect(find.byWidget(el.widget)))
        .where((r) => r.width > 0 && r.left < 400)
        .toList()
      ..sort((a, b) => a.left.compareTo(b.left));
    expect(rects.length, greaterThanOrEqualTo(2));
    // CarouselView pads each item by 4px per side (340 - 8).
    expect(rects.first.width, closeTo(332, 1));
    expect(rects[1].left, lessThan(400));
  });

  testWidgets('resizing between narrow and wide throws no errors', (t) async {
    await t.pumpWidget(_app(PortalCarouselView(cases: _cases(), onSelect: (_) {})));
    for (final double w in <double>[1000, 400, 320, 800, 599, 600, 1200]) {
      _size(t, w);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(PortalCarouselItem), findsWidgets);
    }
  });
}
