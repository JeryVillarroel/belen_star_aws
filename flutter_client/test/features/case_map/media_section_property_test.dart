// Property tests for the media section of SightingDetailPanel (task 5.8).
// Each property runs 100 randomized iterations with a fixed seed.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/media_kind.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/features/sightings/presentation/sighting_list_view.dart'
    show sightingMediaStatusText;
import 'package:belen_star/l10n/app_localizations.dart';

const int _runs = 100;

const _statuses = <String>[
  '',
  'VIDEO_PENDIENTE_REVISION_MANUAL',
  'SIN_ROSTRO_DETECTADO',
  'CASO_SIN_FOTO_PRINCIPAL',
  'ERROR_ANALISIS',
];

String _randStatus(Random r) {
  final k = r.nextInt(_statuses.length + 2);
  if (k < _statuses.length) return _statuses[k];
  return 'UNKNOWN_${r.nextInt(1000)}';
}

String _randUrl(Random r, int n) {
  const exts = ['jpg', 'png', 'mp4', 'MOV', 'webm', 'm4v', 'avi', 'gif'];
  final ext = exts[r.nextInt(exts.length)];
  final query = r.nextBool() ? '?t=${r.nextInt(100)}' : '';
  return 'https://example.test/m$n/file${r.nextInt(1000)}.$ext$query';
}

List<SightingMedia> _randMedia(Random r) {
  final len = r.nextInt(7); // includes empty list
  return [
    for (var i = 0; i < len; i++)
      SightingMedia(
        url: r.nextInt(4) == 0 ? '' : _randUrl(r, i),
        status: _randStatus(r),
      ),
  ];
}

Sighting _sighting(List<SightingMedia> media) => Sighting(
      sightingId: 's1',
      lat: 0,
      lon: 0,
      description: 'd',
      reportedAt: DateTime.utc(2024),
      media: media,
    );

Future<void> _pump(WidgetTester tester, Sighting s, Locale locale) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const SizedBox());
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

void main() {
  const locales = [Locale('en'), Locale('es')];

  // Feature: followup-sighting-detail-panel, Property 16: Media list is shown
  // in order, filtered by non-empty url, with an empty-state fallback
  // **Validates: Requirements 7.2, 7.9**
  testWidgets('Property 16: media filtered, ordered, empty fallback',
      (tester) async {
    final r = Random(16);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final media = _randMedia(r);
      final expected = media.where((m) => m.url.isNotEmpty).toList();
      await _pump(tester, _sighting(media), locale);

      for (var k = 0; k < expected.length; k++) {
        final item = find.byKey(Key('sighting-detail-media-$k'));
        expect(item, findsOneWidget);
        // Order: item k renders as the video or photo kind of expected[k].
        expect(
          find.descendant(
              of: item,
              matching: find.byKey(const Key('sighting-detail-video-icon'))),
          isVideoMedia(expected[k].url) ? findsOneWidget : findsNothing,
        );
        expect(
          find.descendant(
              of: item,
              matching: find.byKey(const Key('sighting-detail-photo-thumb'))),
          isVideoMedia(expected[k].url) ? findsNothing : findsOneWidget,
        );
      }
      expect(find.byKey(Key('sighting-detail-media-${expected.length}')),
          findsNothing);
      expect(find.byKey(const Key('sighting-detail-media-empty')),
          expected.isEmpty ? findsOneWidget : findsNothing);
      if (expected.isEmpty) {
        expect(find.text(l.sightingDetailNoMedia), findsOneWidget);
      }
    }
  });

  // Feature: followup-sighting-detail-panel, Property 17: Media status label
  // matches the shared status helper
  // **Validates: Requirements 7.8**
  testWidgets('Property 17: media status label matches helper', (tester) async {
    final r = Random(17);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final status = _randStatus(r);
      await _pump(
        tester,
        _sighting([SightingMedia(url: _randUrl(r, i), status: status)]),
        locale,
      );
      final expected = sightingMediaStatusText(l, status);
      final item = find.byKey(const Key('sighting-detail-media-0'));
      final label = find.descendant(
          of: item,
          matching: find.byKey(const Key('sighting-detail-media-status')));
      if (expected == null) {
        expect(label, findsNothing);
      } else {
        expect(label, findsOneWidget);
        expect(tester.widget<Text>(label).data, expected);
      }
    }
  });

  // Feature: followup-sighting-detail-panel, Property 18: Media semantic label
  // includes position and total
  // **Validates: Requirements 7.10**
  testWidgets('Property 18: semantic label has position and total',
      (tester) async {
    final r = Random(18);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final media = [
        for (var k = 0, n = 1 + r.nextInt(6); k < n; k++)
          SightingMedia(url: _randUrl(r, k), status: _randStatus(r)),
        // Empty-url entries must not count toward position or total.
        if (r.nextBool()) const SightingMedia(url: ''),
      ];
      final shown = media.where((m) => m.url.isNotEmpty).toList();
      await _pump(tester, _sighting(media), locale);

      for (var k = 0; k < shown.length; k++) {
        final expected = isVideoMedia(shown[k].url)
            ? l.sightingDetailVideoLabel(k + 1, shown.length)
            : l.sightingDetailPhotoLabel(k + 1, shown.length);
        final semantics = find.descendant(
          of: find.byKey(Key('sighting-detail-media-$k')),
          matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == expected),
        );
        expect(semantics, findsOneWidget, reason: 'item $k: $expected');
      }
    }
  });
}
