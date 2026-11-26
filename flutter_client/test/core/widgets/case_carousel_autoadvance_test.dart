import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/widgets/case_carousel.dart';

// Feature: home-profile-carousel, task 5.3: generic CaseCarousel auto-advance
// **Validates: Requirements 8.4, 8.5**

/// Generic item type unrelated to any case model.
class _Thing {
  const _Thing(this.id);
  final int id;
}

const Key _carouselKey = Key('generic-carousel');

List<_Thing> _things(int n) => <_Thing>[for (int i = 0; i < n; i++) _Thing(i)];

Widget _app(int n, {bool disableAnimations = false}) => MaterialApp(
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
        child: w!,
      ),
      home: Scaffold(
        body: CaseCarousel<_Thing>(
          carouselKey: _carouselKey,
          items: _things(n),
          semanticLabel: 'things',
          onSelect: (_) {},
          itemBuilder: (BuildContext context, _Thing item, double photoWidth) =>
              SizedBox(width: photoWidth, child: Text('thing ${item.id}')),
        ),
      ),
    );

void _size(WidgetTester t, double w) {
  t.view.physicalSize = Size(w, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

double _pixels(WidgetTester t) => t
    .state<ScrollableState>(
        find.descendant(of: find.byKey(_carouselKey), matching: find.byType(Scrollable)).first)
    .position
    .pixels;

void main() {
  const Duration interval = Duration(seconds: 5);
  const Duration settle = Duration(seconds: 1);
  final double itemExtent = portalCarouselExtents(1000, reduced: false).itemExtent;

  Future<void> tick(WidgetTester t) async {
    await t.pump(interval);
    await t.pump(settle);
  }

  testWidgets('advances one item every 5 seconds', (t) async {
    _size(t, 1000);
    await t.pumpWidget(_app(5));
    await t.pump();
    expect(_pixels(t), 0);
    await t.pump(const Duration(seconds: 4));
    expect(_pixels(t), 0);
    await t.pump(const Duration(seconds: 1));
    await t.pump(settle);
    expect(_pixels(t), closeTo(itemExtent, 1));
    await tick(t);
    expect(_pixels(t), closeTo(itemExtent * 2, 1));
  });

  testWidgets('loops back to the first item after the last', (t) async {
    _size(t, 1000);
    const int n = 3;
    await t.pumpWidget(_app(n));
    await t.pump();
    for (int i = 0; i < n - 1; i++) {
      await tick(t);
    }
    // The last item cannot reach the start edge, so the scroll stops at the end.
    expect(_pixels(t), closeTo(itemExtent * n - 1000, 1));
    await tick(t);
    expect(_pixels(t), closeTo(0, 1));
  });

  testWidgets('does not advance with reduced motion', (t) async {
    _size(t, 1000);
    await t.pumpWidget(_app(5, disableAnimations: true));
    await t.pump();
    await t.pump(const Duration(seconds: 30));
    await t.pump(const Duration(minutes: 2));
    expect(_pixels(t), 0);
  });

  testWidgets('does not advance while hovered and resumes after the pointer leaves', (t) async {
    _size(t, 1000);
    await t.pumpWidget(_app(5));
    await t.pump();
    final TestGesture mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(t.getCenter(find.byKey(_carouselKey)));
    await t.pump();
    await t.pump(const Duration(seconds: 30));
    expect(_pixels(t), 0);
    await mouse.moveTo(const Offset(1, 790));
    await t.pump();
    await t.pump(const Duration(seconds: 6));
    await t.pump(settle);
    expect(_pixels(t), greaterThan(0));
  });
}
