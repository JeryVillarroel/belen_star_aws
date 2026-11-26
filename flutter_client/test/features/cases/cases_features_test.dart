import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/cases/bloc/case_detail_bloc.dart';
import 'package:belen_star/features/cases/bloc/case_list_bloc.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/cases/presentation/case_detail_screen.dart';
import 'package:belen_star/features/cases/presentation/status_change_dialog.dart';
import 'package:belen_star/l10n/app_localizations.dart';

CaseRecord record({String status = 'ACTIVO', String owner = 'owner'}) =>
    CaseRecord(
      caseId: 'c1',
      ownerSub: owner,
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

class FakeRepo implements CasesRepository {
  Failure? getFailure;
  Failure? updateFailure;
  String status = 'ACTIVO';
  List<HistoryEntry> hist = [];
  final calls = <String>[];
  String? lastListStatus;
  int? lastListLimit;

  @override
  Future<List<CaseRecord>> list({String? status, int limit = 50}) async {
    lastListStatus = status;
    lastListLimit = limit;
    return [record()];
  }

  @override
  Future<CaseRecord> get(String caseId) async {
    if (getFailure != null) throw getFailure!;
    return record(status: status);
  }

  @override
  Future<List<HistoryEntry>> history(String caseId) async => hist;

  @override
  Future<CaseRecord> update(String caseId, CaseData data) async {
    calls.add('update');
    if (updateFailure != null) throw updateFailure!;
    return record(status: status);
  }

  @override
  Future<CaseRecord> changeStatus(
      String caseId, String s, String note) async {
    calls.add('status:$s');
    status = s;
    return record(status: s);
  }
}

const owner = Viewer(
    sub: 'owner', groups: {ProfileGroup.denunciante}, whatsappVerified: true);

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('list bloc sends status filter and limit', () async {
    final repo = FakeRepo();
    final bloc = CaseListBloc(repo)..add(const CaseListOpened());
    await settle();
    expect(repo.lastListLimit, 50);
    bloc.add(const CaseListFilterChanged('CERRADO'));
    await settle();
    expect(repo.lastListStatus, 'CERRADO');
    bloc.add(const CaseListLimitChanged(500));
    await settle();
    expect(repo.lastListLimit, 100);
    expect(bloc.state.status, CaseListStatus.loaded);
    await bloc.close();
  });

  test('detail bloc: 403 and 404 give not-available', () async {
    for (final f in <Failure>[
      const ForbiddenFailure(message: 'x'),
      const NotAvailableFailure(message: 'x'),
    ]) {
      final repo = FakeRepo()..getFailure = f;
      final bloc = CaseDetailBloc(repo, owner)..add(const CaseDetailOpened('c1'));
      await settle();
      expect(bloc.state.status, CaseDetailStatus.notAvailable);
      await bloc.close();
    }
  });

  test('history is shown in ascending order', () async {
    final repo = FakeRepo()
      ..hist = [
        HistoryEntry(eventType: 'B', timestamp: DateTime.utc(2025, 2)),
        HistoryEntry(eventType: 'A', timestamp: DateTime.utc(2025, 1)),
      ];
    final bloc = CaseDetailBloc(repo, owner)..add(const CaseDetailOpened('c1'));
    await settle();
    bloc.add(const CaseHistoryOpened());
    await settle();
    expect([for (final h in bloc.state.history) h.eventType], ['A', 'B']);
    await bloc.close();
  });

  test('edit 409 hides the edit action', () async {
    final repo = FakeRepo()
      ..updateFailure = const ConflictFailure(message: 'x');
    final bloc = CaseDetailBloc(repo, owner)..add(const CaseDetailOpened('c1'));
    await settle();
    expect(bloc.state.canEdit, isTrue);
    bloc.add(CaseEditSubmitted(record().data));
    await settle();
    expect(bloc.state.canEdit, isFalse);
    expect(bloc.state.notice, CaseDetailNotice.editConflict);
    await bloc.close();
  });

  test('status change refreshes; same status and long note skip the API',
      () async {
    final repo = FakeRepo();
    final bloc = CaseDetailBloc(repo, owner)..add(const CaseDetailOpened('c1'));
    await settle();
    bloc.add(const CaseStatusChanged('ACTIVO', ''));
    bloc.add(CaseStatusChanged('CERRADO', 'x' * 1001));
    await settle();
    expect(repo.calls, isEmpty);
    bloc.add(const CaseStatusChanged('EN_INVESTIGACION', 'ok'));
    await settle();
    expect(repo.calls, ['status:EN_INVESTIGACION']);
    expect(bloc.state.record!.status, 'EN_INVESTIGACION');
    expect(bloc.state.notice, CaseDetailNotice.statusUpdated);
    await bloc.close();
  });

  test('staff who is not owner gets no edit action', () async {
    const staff = Viewer(
        sub: 'p', groups: {ProfileGroup.policia}, whatsappVerified: true);
    final bloc = CaseDetailBloc(FakeRepo(), staff)
      ..add(const CaseDetailOpened('c1'));
    await settle();
    expect(bloc.state.canEdit, isFalse);
    expect(bloc.state.capabilities!.canChangeStatus, isTrue);
    expect(bloc.state.capabilities!.showPublishResults, isFalse);
    await bloc.close();
  });

  Widget host(Widget child) => MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      );

  testWidgets('status dialog confirms ENCONTRADO and blocks long note',
      (tester) async {
    StatusChoice? result;
    await tester.pumpWidget(host(Builder(
      builder: (context) => TextButton(
        onPressed: () async => result =
            await showStatusChangeDialog(context, currentStatus: 'ACTIVO'),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    FilledButton submit() =>
        tester.widget<FilledButton>(find.byKey(const Key('status-submit')));
    expect(submit().onPressed, isNull); // same status

    await tester.tap(find.byKey(const Key('status-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Found').last);
    await tester.pumpAndSettle();
    expect(submit().onPressed, isNotNull);

    await tester.enterText(find.byKey(const Key('status-note')), 'x' * 1001);
    await tester.pump();
    expect(submit().onPressed, isNull);

    await tester.enterText(find.byKey(const Key('status-note')), 'ok');
    await tester.pump();
    await tester.tap(find.byKey(const Key('status-submit')));
    await tester.pumpAndSettle();
    expect(result, isNull); // waiting for confirmation
    await tester.tap(find.byKey(const Key('status-confirm')));
    await tester.pumpAndSettle();
    expect(result, (status: 'ENCONTRADO', note: 'ok'));
  });

  testWidgets('detail shows publish results only to owner and map slot',
      (tester) async {
    Widget screen(Viewer v) => RepositoryProvider<CasesRepository>.value(
          key: ValueKey(v.sub),
          value: FakeRepo(),
          child: host(CaseDetailScreen(
            caseId: 'c1',
            viewer: v,
            onBackToList: () {},
            mapSlotBuilder: (_, _, _) => const Text('MAP-SLOT'),
          )),
        );
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(screen(owner));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('publish-none')), findsOneWidget);
    expect(find.text('MAP-SLOT'), findsOneWidget);

    const reporter = Viewer(
        sub: 'r', groups: {ProfileGroup.reportador}, whatsappVerified: true);
    await tester.pumpWidget(screen(reporter));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('publish-none')), findsNothing);
    expect(find.text('MAP-SLOT'), findsNothing);
  });
}
