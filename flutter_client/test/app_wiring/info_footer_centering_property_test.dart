import 'dart:math';

import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glados/glados.dart' hide expect;

import '../support/pump_in_themes.dart';

void main() {
  // Feature: flutter-ui-ux-redesign, Property 1: InfoFooter link block is horizontally centered at any width
  // **Validates: Requirements 5.23, 5.30, 5.32**
  testWidgets(
      'Feature: flutter-ui-ux-redesign, Property 1: InfoFooter link block is horizontally centered at any width',
      (WidgetTester tester) async {
    final Random r = Random(20260101);
    // Glados generator for widths in [320, 2560]; directions drawn per run.
    final Generator<int> widths = any.intInRange(320, 2561);
    for (int i = 0; i < 100; i++) {
      final double width = widths(r, 20).value.toDouble();
      final TextDirection dir =
          r.nextBool() ? TextDirection.ltr : TextDirection.rtl;
      await pumpInTheme(
        tester,
        Directionality(textDirection: dir, child: const InfoFooter()),
        mode: i.isEven ? ThemeMode.light : ThemeMode.dark,
        size: Size(width, 800),
      );
      expect(tester.takeException(), isNull,
          reason: 'iteration $i width=$width dir=$dir');

      final Rect footer = tester.getRect(find.byType(InfoFooter));
      final Rect block = tester.getRect(
        find.descendant(
            of: find.byType(InfoFooter), matching: find.byType(Wrap)),
      );
      expect((block.center.dx - footer.center.dx).abs(), lessThanOrEqualTo(1.0),
          reason:
              'iteration $i width=$width dir=$dir block=$block footer=$footer');
    }
  });
}
