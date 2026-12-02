// Property tests for the contact section of SightingDetailPanel (task 5.6).
// Each property runs 100 randomized iterations with a fixed seed.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

const int _runs = 100;

String _randValue(Random r) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789+-.@_ ()áñ';
  final len = 1 + r.nextInt(40);
  final s = String.fromCharCodes(
    List<int>.generate(len, (_) => chars.codeUnitAt(r.nextInt(chars.length))),
  ).trim();
  return s.isEmpty ? '5' : s;
}

Sighting _sighting({required String phone, required String email}) => Sighting(
      sightingId: 's1',
      lat: 0,
      lon: 0,
      description: 'd',
      reportedAt: DateTime.utc(2024),
      reporter: ReporterInfo(phone: phone, email: email),
    );

Future<void> _pump(
  WidgetTester tester,
  Sighting s,
  Locale locale, {
  SightingCopyCallback? onCopy,
}) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // Reset the app so each iteration starts without a pending snackbar.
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
          child: SightingDetailPanel(
            sighting: s,
            onClose: () {},
            onCopy: onCopy,
          ),
        ),
      ),
    ),
  );
}

void main() {
  const locales = [Locale('en'), Locale('es')];

  // Feature: followup-sighting-detail-panel, Property 13: Contact fields are
  // shown or a fallback is shown
  // **Validates: Requirements 6.2, 6.3, 6.4**
  testWidgets('Property 13: contact fields or fallback', (tester) async {
    final r = Random(13);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      // Cycle all four empty/non-empty combinations, randomized values.
      final phone = (i % 4 & 1) == 0 ? '' : _randValue(r);
      final email = (i % 4 & 2) == 0 ? '' : _randValue(r);
      await _pump(tester, _sighting(phone: phone, email: email), locale);

      final phoneFinder = find.byKey(const Key('sighting-detail-phone'));
      final emailFinder = find.byKey(const Key('sighting-detail-email'));
      expect(phoneFinder, phone.isEmpty ? findsNothing : findsOneWidget);
      expect(emailFinder, email.isEmpty ? findsNothing : findsOneWidget);
      if (phone.isNotEmpty) {
        expect(tester.widget<SelectableText>(phoneFinder).data, phone);
      }
      if (email.isNotEmpty) {
        expect(tester.widget<SelectableText>(emailFinder).data, email);
      }
      final bothEmpty = phone.isEmpty && email.isEmpty;
      expect(find.byKey(const Key('sighting-detail-contact-na')),
          bothEmpty ? findsOneWidget : findsNothing);
      if (bothEmpty) {
        expect(find.text(l.sightingDetailContactNA), findsOneWidget);
      }
    }
  });

  // Feature: followup-sighting-detail-panel, Property 14: Copy control copies
  // the exact field value
  // **Validates: Requirements 6.5, 6.6**
  testWidgets('Property 14: copy control copies exact value', (tester) async {
    final r = Random(14);
    for (var i = 0; i < _runs; i++) {
      final locale = locales[i % 2];
      final l = await AppLocalizations.delegate.load(locale);
      final phone = _randValue(r);
      final email = _randValue(r);
      final copyPhone = r.nextBool();
      final copied = <String>[];
      await _pump(
        tester,
        _sighting(phone: phone, email: email),
        locale,
        onCopy: (text) async => copied.add(text),
      );

      await tester.tap(find.byKey(Key(
          copyPhone ? 'sighting-detail-copy-phone' : 'sighting-detail-copy-email')));
      await tester.pump();

      expect(copied, [copyPhone ? phone : email]);
      expect(find.text(l.sightingDetailCopied), findsOneWidget);
    }
  });
}
