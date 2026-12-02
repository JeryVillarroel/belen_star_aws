// Case detail layout (Requirement 20.13 to 20.21): follow-up next to change
// status, the photos button inside the Media section, and the publish
// controls in their own Publish section.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/section_header.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_detail_screen.dart';
import 'package:belen_star/l10n/app_localizations.dart';

CaseRecord _record() => CaseRecord(
  caseId: 'c1',
  ownerSub: 'owner',
  status: 'ACTIVO',
  data: CaseData(
    fullName: 'Ana',
    age: 10,
    gender: 'F',
    lastSeenAt: DateTime.utc(2025, 1, 1, 12),
    lat: 1,
    lon: 2,
    address: 'Calle 1',
    clothing: 'Rojo',
    contact: const ComplainantContact(fullName: 'Mama'),
  ),
  createdAt: DateTime.utc(2025, 1, 1),
  updatedAt: DateTime.utc(2025, 1, 1),
);

class _Repo implements CasesRepository {
  @override
  Future<List<CaseRecord>> list({String? status, int limit = 50}) async => [
    _record(),
  ];

  @override
  Future<CaseRecord> get(String caseId) async => _record();

  @override
  Future<List<HistoryEntry>> history(String caseId) async => [];

  @override
  Future<CaseRecord> update(String caseId, CaseData data) async => _record();

  @override
  Future<CaseRecord> changeStatus(String caseId, String s, String note) async =>
      _record();
}

const _owner = Viewer(
  sub: 'owner',
  groups: {ProfileGroup.denunciante},
  whatsappVerified: true,
);
const _other = Viewer(
  sub: 'r',
  groups: {ProfileGroup.reportador},
  whatsappVerified: true,
);

Future<void> _pump(
  WidgetTester tester,
  Viewer viewer,
  ThemeData theme, {
  void Function(String)? onFollowUp,
  void Function(String)? onMedia,
}) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepositoryProvider<CasesRepository>.value(
      key: ValueKey(viewer.sub),
      value: _Repo(),
      child: MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CaseDetailScreen(
            caseId: 'c1',
            viewer: viewer,
            onBackToList: () {},
            onOpenFollowUp: onFollowUp ?? (_) {},
            onOpenMedia: onMedia ?? (_) {},
            publishSlotBuilder: (_, _, _) => const Text('PUBLISH-SLOT'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _cardWithTitle(String title) => find.ancestor(
  of: find.descendant(
    of: find.byType(SectionHeader),
    matching: find.text(title),
  ),
  matching: find.byType(BorderedCard),
);

void main() {
  for (final e in {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  }.entries) {
    final theme = e.value;
    group(e.key, () {
      testWidgets(
        'follow-up is a FilledButton in the same row as change status',
        (tester) async {
          final opened = <String>[];
          await _pump(tester, _owner, theme, onFollowUp: opened.add);
          final followUp = find.byKey(const Key('open-follow-up'));
          expect(followUp, findsOneWidget);
          expect(tester.widget(followUp), isA<FilledButton>());
          final row = find.ancestor(
            of: find.byKey(const Key('action-status')),
            matching: find.byType(Wrap),
          );
          expect(
            find.descendant(of: row.first, matching: followUp),
            findsOneWidget,
          );
          await tester.tap(followUp);
          expect(opened, ['c1']);
        },
      );

      testWidgets('photos button sits inside the Media section card', (
        tester,
      ) async {
        final opened = <String>[];
        await _pump(tester, _owner, theme, onMedia: opened.add);
        final media = find.byKey(const Key('open-media'));
        expect(
          find.descendant(of: _cardWithTitle('Media'), matching: media),
          findsOneWidget,
        );
        expect(tester.widget(media), isA<FilledButton>());
        await tester.tap(media);
        expect(opened, ['c1']);
      });

      testWidgets('publish controls render inside a Publish section card', (
        tester,
      ) async {
        await _pump(tester, _owner, theme);
        expect(
          find.descendant(
            of: _cardWithTitle('Publish'),
            matching: find.text('PUBLISH-SLOT'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('action buttons are FilledButtons in the secondary color', (
        tester,
      ) async {
        await _pump(tester, _owner, theme);
        for (final k in [
          'action-edit',
          'action-status',
          'open-follow-up',
          'open-media',
        ]) {
          final f = find.byKey(Key(k));
          expect(tester.widget(f), isA<FilledButton>(), reason: k);
          final material = tester.widget<Material>(
            find.descendant(of: f, matching: find.byType(Material)).first,
          );
          expect(material.color, theme.colorScheme.secondary, reason: k);
        }
      });

      testWidgets('viewer without capabilities sees none of these controls', (
        tester,
      ) async {
        await _pump(tester, _other, theme);
        expect(find.byKey(const Key('open-follow-up')), findsNothing);
        expect(find.byKey(const Key('open-media')), findsNothing);
        expect(find.text('PUBLISH-SLOT'), findsNothing);
        expect(find.text('Publish'), findsNothing);
      });
    });
  }
}
