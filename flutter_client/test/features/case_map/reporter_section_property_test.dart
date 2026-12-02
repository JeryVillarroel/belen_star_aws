// Property tests for the reporter section of SightingDetailPanel (task 5.4).
// Each property runs 100 randomized iterations with a fixed seed.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

const int _runs = 100;

String _randName(Random r) {
  const chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ áéíóúñ.-';
  final len = 1 + r.nextInt(60);
  final s = String.fromCharCodes(
    List<int>.generate(len, (_) => chars.codeUnitAt(r.nextInt(chars.length))),
  ).trim();
  return s.isEmpty ? 'x' : s;
}

Sighting _sighting({String? name, required DateTime reportedAt}) => Sighting(
      sightingId: 's1',
      lat: 0,
      lon: 0,
      description: 'd',
      reportedAt: reportedAt,
      reporter: ReporterInfo(name: name),
    );

Future<void> _pump(WidgetTester tester, Sighting s, Locale locale) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SightingDetailPanel(sighting: s, onClose: () {}),
        ),
      ),
    ),
  );
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  const locales = [Locale('en'), Locale('es')];

  // Feature: followup-sighting-detail-panel, Property 11: Reporter name is
  // shown or a fallback is shown
  // **Validates: Requirements 5.2, 5.3**
  testWidgets('Property 11: reporter name or fallback', (tester) async {
    final r = Random(11);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final String? name = switch (i % 4) {
        0 => null,
        1 => '',
        _ => _randName(r),
      };
      await _pump(
          tester, _sighting(name: name, reportedAt: DateTime.utc(2024)), locale);
      expect(
        _textOf(tester, 'sighting-detail-reporter-name'),
        (name == null || name.isEmpty) ? l.sightingDetailNameNotProvided : name,
      );
    }
  });

  // Feature: followup-sighting-detail-panel, Property 12: Report date is
  // formatted or a fallback is shown
  // **Validates: Requirements 5.4, 5.5, 5.6**
  testWidgets('Property 12: report date formatted with UTC tooltip',
      (tester) async {
    final r = Random(12);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final reported =
          DateTime.utc(2000).add(Duration(minutes: r.nextInt(20000000)));
      await _pump(tester, _sighting(reportedAt: reported), locale);

      final expected = timeDisplay(reported);
      expect(_textOf(tester, 'sighting-detail-report-date'), expected.local);
      final tip = tester.widget<Tooltip>(find.ancestor(
        of: find.byKey(const Key('sighting-detail-report-date')),
        matching: find.byType(Tooltip),
      ));
      expect(tip.message, expected.utcIso);
      // Own label, separate from the sighting time.
      expect(_textOf(tester, 'sighting-detail-report-date-label'),
          l.sightingDetailReportDateLabel);
    }
  });

  // Report_Date is non-nullable in Sighting, so the fallback is exercised
  // through the helper that the panel uses for a missing report date.
  // **Validates: Requirements 5.6**
  test('Property 12: missing report date yields no display (fallback)', () {
    expect(sightingDetailReportDate(null), isNull);
  });
}
