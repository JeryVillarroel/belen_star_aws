// Property test for horizontal overflow of SightingDetailPanel (task 5.9).
// Runs 100 randomized iterations with a fixed seed.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

const int _runs = 100;

/// Long string, optionally without spaces, mixing Latin, non-Latin and emoji.
String _longString(Random r) {
  const pieces = ['abc', 'XYZ', '0123', 'ñá', '漢字', 'Привет', '😀', '@', '.', '_'];
  final useSpaces = r.nextBool();
  final b = StringBuffer();
  final target = 80 + r.nextInt(400);
  while (b.length < target) {
    b.write(pieces[r.nextInt(pieces.length)]);
    if (useSpaces && r.nextInt(8) == 0) b.write(' ');
  }
  return b.toString();
}

void main() {
  // Feature: followup-sighting-detail-panel, Property 19: No horizontal
  // overflow across viewport widths and long content
  // **Validates: Requirements 9.6**
  testWidgets('Property 19: no horizontal overflow', (tester) async {
    final r = Random(19);
    const locales = [Locale('en'), Locale('es')];
    for (var i = 0; i < _runs; i++) {
      final width = i == 0 ? 320.0 : 320 + r.nextDouble() * 960;
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sighting = Sighting(
        sightingId: 's1',
        lat: 0,
        lon: 0,
        description: _longString(r),
        address: _longString(r),
        reportedAt: DateTime.utc(2024),
        reporter: ReporterInfo(
          name: _longString(r),
          phone: _longString(r),
          email: _longString(r),
        ),
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          locale: locales[i % 2],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SightingDetailPanel(sighting: sighting, onClose: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      // Overflow errors are reported as exceptions during layout/paint.
      expect(tester.takeException(), isNull, reason: 'width=$width');

      // The panel must not introduce horizontal scrolling.
      final horizontal = find.descendant(
        of: find.byType(SightingDetailPanel),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.horizontal,
        ),
      );
      expect(horizontal, findsNothing, reason: 'width=$width');

      // The panel fits within the viewport width.
      expect(tester.getSize(find.byType(SightingDetailPanel)).width,
          lessThanOrEqualTo(width + 0.01));
    }
  });
}
