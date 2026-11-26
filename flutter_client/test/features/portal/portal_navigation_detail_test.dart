import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _CountingRepo implements PortalRepository {
  _CountingRepo(this.result);
  final List<PublicCase> result;
  int calls = 0;
  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) async {
    calls++;
    return result;
  }
}

const _cases = [
  PublicCase(caseId: 'a1', fullName: 'Uno Perez', country: 'US'),
  PublicCase(caseId: 'b2', fullName: 'Dos Lopez', country: 'US'),
];

Future<_CountingRepo> _pump(WidgetTester t, {required String initial}) async {
  t.view.physicalSize = const Size(1000, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = _CountingRepo(_cases);
  final bloc = PortalBloc(repository: repo);
  addTearDown(bloc.close);
  final router = GoRouter(initialLocation: initial, routes: [
    GoRoute(
      path: '/',
      builder: (_, __) => Scaffold(
        body: BlocProvider.value(value: bloc, child: const PortalPage(hasSession: false)),
      ),
    ),
    GoRoute(
      path: '/cases/public/:id',
      builder: (_, s) => Scaffold(
        body: BlocProvider.value(
          value: bloc,
          child: PortalCaseDetailPage(caseId: s.pathParameters['id']!, hasSession: false),
        ),
      ),
    ),
    GoRoute(path: '/login', builder: (_, __) => const SizedBox()),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(MaterialApp.router(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  return repo;
}

void main() {
  group('Portal navigation and detail', () {
    testWidgets('selecting a carousel item opens /cases/public/{caseId} without a second fetch',
        (t) async {
      final repo = await _pump(t, initial: '/');
      expect(repo.calls, 1);
      await t.tap(find.text('Uno Perez').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      final router = GoRouter.of(t.element(find.byKey(const Key('portal-report-sighting'))));
      expect(router.routeInformationProvider.value.uri.path, '/cases/public/a1');
      expect(find.text('Uno Perez'), findsWidgets);
      expect(find.byKey(const Key('portal-report-sighting')), findsOneWidget);
      expect(find.text(AppLocalizations.of(t.element(find.byKey(const Key('portal-report-sighting'))))!.portalBackToPortal),
          findsOneWidget);
      expect(repo.calls, 1);
    });

    testWidgets('opening the detail directly loads the list and shows the case', (t) async {
      final repo = await _pump(t, initial: '/cases/public/b2');
      expect(repo.calls, 1);
      expect(find.text('Dos Lopez'), findsWidgets);
      expect(find.byKey(const Key('portal-report-sighting')), findsOneWidget);
      expect(find.byKey(const Key('portal-detail-missing')), findsNothing);
    });

    testWidgets('unknown id shows the not-available message with a back link', (t) async {
      await _pump(t, initial: '/cases/public/zzz');
      expect(find.byKey(const Key('portal-detail-missing')), findsOneWidget);
      expect(find.byKey(const Key('portal-report-sighting')), findsNothing);
      expect(find.byType(TextButton), findsOneWidget);
    });
  });
}


