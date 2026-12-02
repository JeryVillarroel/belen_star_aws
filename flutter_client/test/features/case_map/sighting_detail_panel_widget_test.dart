// Widget tests for SightingDetailPanel behavior (task 5.10).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

Sighting _sighting({
  String phone = '',
  String email = '',
  List<SightingMedia> media = const [],
}) => Sighting(
  sightingId: 's1',
  lat: 1,
  lon: 2,
  description: 'seen near the park',
  reportedAt: DateTime.utc(2024, 5, 1, 10),
  reporter: ReporterInfo(phone: phone, email: email),
  media: media,
);

Future<void> _pump(
  WidgetTester tester,
  Sighting s, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double width = 900,
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      theme: theme,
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
            onCopy: (_) async {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  const photo = SightingMedia(url: 'https://example.invalid/a.jpg');

  testWidgets('section containers are always present when empty', (
    tester,
  ) async {
    await _pump(tester, _sighting());
    expect(find.byKey(const Key('sighting-detail-reporter')), findsOneWidget);
    expect(find.byKey(const Key('sighting-detail-contact')), findsOneWidget);
    expect(find.byKey(const Key('sighting-detail-media')), findsOneWidget);
    expect(find.byKey(const Key('sighting-detail-contact-na')), findsOneWidget);
    expect(
      find.byKey(const Key('sighting-detail-media-empty')),
      findsOneWidget,
    );
  });

  testWidgets('tapping a photo opens the enlarged dialog and it closes', (
    tester,
  ) async {
    await _pump(tester, _sighting(media: const [photo]));
    await tester.tap(find.byKey(const Key('sighting-detail-photo-thumb')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('sighting-detail-photo-dialog')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('sighting-detail-photo-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sighting-detail-photo-dialog')), findsNothing);
  });

  testWidgets('a photo that fails to load shows the broken-image icon', (
    tester,
  ) async {
    await _pump(tester, _sighting(media: const [photo]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const Key('sighting-detail-broken-image')),
      findsOneWidget,
    );
  });

  testWidgets('interactive controls are at least 44x44', (tester) async {
    await _pump(
      tester,
      _sighting(
        phone: '555-1234',
        email: 'a@b.co',
        media: const [
          photo,
          SightingMedia(url: 'https://example.invalid/v.mp4'),
        ],
      ),
    );
    for (final k in const [
      'sighting-detail-close',
      'sighting-detail-copy-phone',
      'sighting-detail-copy-email',
      'sighting-detail-open-video',
    ]) {
      final size = tester.getSize(find.byKey(Key(k)));
      expect(size.width, greaterThanOrEqualTo(44), reason: k);
      expect(size.height, greaterThanOrEqualTo(44), reason: k);
    }
  });

  testWidgets('close and copy controls are reachable by keyboard', (
    tester,
  ) async {
    await _pump(tester, _sighting(phone: '555-1234'));
    for (final k in const [
      'sighting-detail-close',
      'sighting-detail-copy-phone',
    ]) {
      final ctx = tester.element(
        find.descendant(
          of: find.byKey(Key(k)),
          matching: find.byType(Icon),
        ),
      );
      var focused = false;
      for (var i = 0; i < 10 && !focused; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        focused = Focus.of(ctx).hasFocus;
      }
      expect(focused, isTrue, reason: k);
    }
  });

  testWidgets('builds in English and Spanish with localized text', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('es')]) {
      final l = await AppLocalizations.delegate.load(locale);
      await _pump(tester, _sighting(), locale: locale);
      expect(find.text(l.sightingDetailTitle), findsOneWidget);
      expect(find.text(l.sightingDetailContactNA), findsOneWidget);
      expect(find.text(l.sightingDetailNoMedia), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final es = await AppLocalizations.delegate.load(const Locale('es'));
    expect(en.sightingDetailTitle, isNot(es.sightingDetailTitle));
  });

  testWidgets('renders in light and dark themes without errors', (
    tester,
  ) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await _pump(
        tester,
        _sighting(phone: '555', email: 'a@b.co', media: const [photo]),
        theme: theme,
        width: 320,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('sighting-detail-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
