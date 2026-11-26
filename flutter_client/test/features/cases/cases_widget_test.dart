import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_detail_screen.dart';
import 'package:belen_star/features/cases/presentation/status_change_dialog.dart';
import 'package:belen_star/l10n/app_localizations.dart';

CaseRecord _record(String status) => CaseRecord(
      caseId: 'c1',
      ownerSub: 'owner',
      status: status,
      data: CaseData(
        fullName: 'Ana',
        age: 10,
        gender: 'F',
        lastSeenAt: DateTime.utc(2025, 1, 1, 12),
        lat: 1,
        lon: 2,
        address: 'Calle 1',
        clothing: 'Rojo',
        contact: const ComplainantContact(
            fullName: 'Mama', phone: '+50212345678', email: 'm@x.com'),
      ),
      createdAt: DateTime.utc(2025, 1, 1),
      updatedAt: DateTime.utc(2025, 1, 1),
    );

class _Repo implements CasesRepository {
  _Repo({this.getFailure, this.statusFailure, this.updateFailure});

  final Failure? getFailure;
  final Failure? statusFailure;
  final Failure? updateFailure;
  final calls = <String>[];
  String status = 'ACTIVO';

  @override
  Future<List<CaseRecord>> list({String? status, int limit = 50}) async =>
      [_record(this.status)];

  @override
  Future<CaseRecord> get(String caseId) async {
    if (getFailure != null) throw getFailure!;
    return _record(status);
  }

  @override
  Future<List<HistoryEntry>> history(String caseId) async => [];

  @override
  Future<CaseRecord> update(String caseId, CaseData data) async {
    calls.add('update');
    if (updateFailure != null) throw updateFailure!;
    return _record(status);
  }

  @override
  Future<CaseRecord> changeStatus(String caseId, String s, String note) async {
    calls.add('status:$s');
    if (statusFailure != null) {
      // The server moved the case to a final state meanwhile.
      status = 'CERRADO';
      throw statusFailure!;
    }
    status = s;
    return _record(s);
  }
}

const _owner = Viewer(
    sub: 'owner', groups: {ProfileGroup.denunciante}, whatsappVerified: true);
const _staff = Viewer(
    sub: 'p', groups: {ProfileGroup.policia}, whatsappVerified: true);
const _other = Viewer(
    sub: 'r', groups: {ProfileGroup.reportador}, whatsappVerified: true);

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

Widget _screen(Viewer v, _Repo repo, {VoidCallback? onBack}) =>
    RepositoryProvider<CasesRepository>.value(
      key: ValueKey('${v.sub}-${repo.hashCode}'),
      value: repo,
      child: _host(CaseDetailScreen(
        caseId: 'c1',
        viewer: v,
        onBackToList: onBack ?? () {},
        mapSlotBuilder: (_, _, _) => const Text('MAP-SLOT'),
      )),
    );

Future<void> _pump(WidgetTester tester, Widget w) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(w);
  await tester.pumpAndSettle();
}

Future<void> _pickStatus(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const Key('status-select')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('capability gating', () {
    testWidgets('owner sees edit, status, publish results and map',
        (tester) async {
      await _pump(tester, _screen(_owner, _Repo()));
      expect(find.byKey(const Key('action-edit')), findsOneWidget);
      expect(find.byKey(const Key('action-status')), findsOneWidget);
      expect(find.byKey(const Key('publish-none')), findsOneWidget);
      expect(find.text('MAP-SLOT'), findsOneWidget);
    });

    testWidgets('staff sees status and map, but no edit or publish results',
        (tester) async {
      await _pump(tester, _screen(_staff, _Repo()));
      expect(find.byKey(const Key('action-edit')), findsNothing);
      expect(find.byKey(const Key('action-status')), findsOneWidget);
      expect(find.byKey(const Key('publish-none')), findsNothing);
      expect(find.text('MAP-SLOT'), findsOneWidget);
    });

    testWidgets('other viewer sees none of the gated controls',
        (tester) async {
      await _pump(tester, _screen(_other, _Repo()));
      expect(find.byKey(const Key('case-status')), findsOneWidget);
      expect(find.byKey(const Key('action-edit')), findsNothing);
      expect(find.byKey(const Key('action-status')), findsNothing);
      expect(find.byKey(const Key('publish-none')), findsNothing);
      expect(find.text('MAP-SLOT'), findsNothing);
    });
  });

  group('status change', () {
    testWidgets('CERRADO asks for confirmation; cancelling sends nothing',
        (tester) async {
      final repo = _Repo();
      await _pump(tester, _screen(_owner, repo));
      await tester.tap(find.byKey(const Key('action-status')));
      await tester.pumpAndSettle();
      await _pickStatus(tester, 'Closed');
      await tester.tap(find.byKey(const Key('status-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Confirm status change'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
    });

    testWidgets('ENCONTRADO confirmation sends the change', (tester) async {
      final repo = _Repo();
      await _pump(tester, _screen(_owner, repo));
      await tester.tap(find.byKey(const Key('action-status')));
      await tester.pumpAndSettle();
      await _pickStatus(tester, 'Found');
      await tester.tap(find.byKey(const Key('status-submit')));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
      await tester.tap(find.byKey(const Key('status-confirm')));
      await tester.pumpAndSettle();
      expect(repo.calls, ['status:ENCONTRADO']);
      expect(find.text('Status updated.'), findsOneWidget);
    });

    testWidgets('non-final status needs no confirmation', (tester) async {
      final repo = _Repo();
      await _pump(tester, _screen(_owner, repo));
      await tester.tap(find.byKey(const Key('action-status')));
      await tester.pumpAndSettle();
      await _pickStatus(tester, 'Under investigation');
      await tester.tap(find.byKey(const Key('status-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('status-confirm')), findsNothing);
      expect(repo.calls, ['status:EN_INVESTIGACION']);
    });

    testWidgets('409 on status shows the conflict message and reloads',
        (tester) async {
      final repo = _Repo(statusFailure: const ConflictFailure(message: 'x'));
      await _pump(tester, _screen(_owner, repo));
      await tester.tap(find.byKey(const Key('action-status')));
      await tester.pumpAndSettle();
      await _pickStatus(tester, 'Under investigation');
      await tester.tap(find.byKey(const Key('status-submit')));
      await tester.pumpAndSettle();
      expect(
          find.text(
              'The case status changed while you were working. The case was reloaded.'),
          findsOneWidget);
      expect(find.text('Closed'), findsWidgets); // reloaded record
      expect(find.byKey(const Key('action-edit')), findsNothing);
    });
  });

  testWidgets('409 on edit shows the message and hides the edit action',
      (tester) async {
    final repo = _Repo(updateFailure: const ConflictFailure(message: 'x'));
    await _pump(tester, _screen(_owner, repo));
    expect(find.byKey(const Key('action-edit')), findsOneWidget);
    final bloc = BlocProvider.of<CaseDetailBloc>(
        tester.element(find.byKey(const Key('action-status'))));
    bloc.add(CaseEditSubmitted(_record('ACTIVO').data));
    await tester.pumpAndSettle();
    expect(find.text('A found or closed case cannot be edited.'),
        findsOneWidget);
    expect(find.byKey(const Key('action-edit')), findsNothing);
  });

  group('not available', () {
    for (final f in <Failure>[
      const ForbiddenFailure(message: 'x'),
      const NotAvailableFailure(message: 'x'),
    ]) {
      testWidgets('${f.runtimeType} shows the state with a link back',
          (tester) async {
        var back = 0;
        await _pump(
            tester, _screen(_other, _Repo(getFailure: f), onBack: () => back++));
        expect(find.byKey(const Key('case-not-available')), findsOneWidget);
        expect(find.byKey(const Key('case-status')), findsNothing);
        await tester.tap(find.byKey(const Key('case-back-to-list')));
        expect(back, 1);
      });
    }
  });

  testWidgets('status dialog returns the choice for a non-final status',
      (tester) async {
    StatusChoice? result;
    await tester.pumpWidget(_host(Builder(
      builder: (context) => TextButton(
        onPressed: () async => result =
            await showStatusChangeDialog(context, currentStatus: 'ACTIVO'),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _pickStatus(tester, 'Under investigation');
    await tester.tap(find.byKey(const Key('status-submit')));
    await tester.pumpAndSettle();
    expect(result, (status: 'EN_INVESTIGACION', note: ''));
  });
}
