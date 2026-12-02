// Property tests for the facts section of SightingDetailPanel (task 5.2).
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

String _randString(Random r, {int maxLen = 300, bool allowEmpty = true}) {
  const chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,;:-_áéíóúñ¿?¡!';
  final len = (allowEmpty ? 0 : 1) + r.nextInt(maxLen);
  final s = String.fromCharCodes(
    List<int>.generate(len, (_) => chars.codeUnitAt(r.nextInt(chars.length))),
  );
  // Avoid leading/trailing whitespace so exact-text finders stay reliable.
  final t = s.trim();
  return (!allowEmpty && t.isEmpty) ? 'x' : t;
}

double _randCoord(Random r, double bound) =>
    (r.nextDouble() * 2 - 1) * bound * (r.nextBool() ? 1 : 0.001);

Sighting _sighting(
  Random r, {
  String? description,
  String? address,
  bool? likelyMatch,
  double? matchScore,
  bool nullScore = false,
  double? lat,
  double? lon,
  DateTime? seenAt,
  DateTime? reportedAt,
}) =>
    Sighting(
      sightingId: 's${r.nextInt(1000)}',
      lat: lat ?? 0,
      lon: lon ?? 0,
      description: description ?? 'd',
      address: address,
      seenAt: seenAt,
      reportedAt: reportedAt ?? DateTime.utc(2024, 1, 1),
      matchScore: nullScore ? null : matchScore,
      likelyMatch: likelyMatch ?? false,
    );

Future<void> _pump(WidgetTester tester, Sighting s) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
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
  late AppLocalizations l;

  setUpAll(() async {
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  // Feature: followup-sighting-detail-panel, Property 5: Sighting time display
  // matches the shared time helper
  // **Validates: Requirements 4.1**
  testWidgets('Property 5: time text and tooltip match timeDisplay',
      (tester) async {
    final r = Random(5);
    for (var i = 0; i < _runs; i++) {
      final seen = r.nextBool()
          ? DateTime.utc(2000).add(Duration(minutes: r.nextInt(20000000)))
          : null;
      final reported =
          DateTime.utc(2000).add(Duration(minutes: r.nextInt(20000000)));
      final s = _sighting(r, seenAt: seen, reportedAt: reported);
      await _pump(tester, s);
      final expected = timeDisplay(s.effectiveTime);
      expect(_textOf(tester, 'sighting-detail-time'), expected.local);
      final tip = tester.widget<Tooltip>(find.ancestor(
        of: find.byKey(const Key('sighting-detail-time')),
        matching: find.byType(Tooltip),
      ));
      expect(tip.message, expected.utcIso);
    }
  });

  // Feature: followup-sighting-detail-panel, Property 6: Description is shown
  // in full, with an empty-description fallback
  // **Validates: Requirements 4.2, 4.3**
  testWidgets('Property 6: description in full or fallback', (tester) async {
    final r = Random(6);
    for (var i = 0; i < _runs; i++) {
      final desc = i % 10 == 0 ? '' : _randString(r, maxLen: 600);
      await _pump(tester, _sighting(r, description: desc));
      final shown = _textOf(tester, 'sighting-detail-description');
      expect(shown, desc.isEmpty ? l.sightingsNoDescription : desc);
      expect(
          tester
              .widget<Text>(find.byKey(const Key('sighting-detail-description')))
              .maxLines,
          isNull);
    }
  });

  // Feature: followup-sighting-detail-panel, Property 7: Match score text
  // matches the shared score helper
  // **Validates: Requirements 4.4**
  testWidgets('Property 7: score text matches sightingScoreText',
      (tester) async {
    final r = Random(7);
    for (var i = 0; i < _runs; i++) {
      final nullScore = i % 5 == 0;
      final score = r.nextDouble() * 100;
      await _pump(
          tester, _sighting(r, matchScore: score, nullScore: nullScore));
      expect(_textOf(tester, 'sighting-detail-score'),
          sightingDetailScoreText(l, nullScore ? null : score));
      if (nullScore) {
        expect(_textOf(tester, 'sighting-detail-score'), l.sightingsScoreNA);
      } else {
        expect(_textOf(tester, 'sighting-detail-score'),
            l.sightingsScore(score.toStringAsFixed(1)));
      }
    }
  });

  // Feature: followup-sighting-detail-panel, Property 8: Likely-match badge
  // reflects the flag
  // **Validates: Requirements 4.5**
  testWidgets('Property 8: badge shown iff likelyMatch', (tester) async {
    final r = Random(8);
    for (var i = 0; i < _runs; i++) {
      final flag = r.nextBool();
      await _pump(tester, _sighting(r, likelyMatch: flag));
      expect(find.byKey(const Key('sighting-detail-likely-match')),
          flag ? findsOneWidget : findsNothing);
      expect(find.text(l.sightingsLikelyMatch),
          flag ? findsOneWidget : findsNothing);
    }
  });

  // Feature: followup-sighting-detail-panel, Property 9: Coordinates are shown
  // with five decimal places
  // **Validates: Requirements 4.6**
  testWidgets('Property 9: coordinates with five decimals', (tester) async {
    final r = Random(9);
    for (var i = 0; i < _runs; i++) {
      final lat = _randCoord(r, 90);
      final lon = _randCoord(r, 180);
      await _pump(tester, _sighting(r, lat: lat, lon: lon));
      expect(
        _textOf(tester, 'sighting-detail-coordinates'),
        l.sightingsCoordinates(
            lat.toStringAsFixed(5), lon.toStringAsFixed(5)),
      );
    }
  });

  // Feature: followup-sighting-detail-panel, Property 10: Address is shown
  // only when non-empty
  // **Validates: Requirements 4.7**
  testWidgets('Property 10: address shown iff non-empty', (tester) async {
    final r = Random(10);
    for (var i = 0; i < _runs; i++) {
      final String? address = switch (i % 4) {
        0 => null,
        1 => '',
        _ => _randString(r, allowEmpty: false),
      };
      await _pump(tester, _sighting(r, address: address));
      if (address == null || address.isEmpty) {
        expect(find.byKey(const Key('sighting-detail-address')), findsNothing);
      } else {
        expect(_textOf(tester, 'sighting-detail-address'), address);
      }
    }
  });
}
