import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _Repo implements PortalRepository {
  _Repo(this.result);
  final List<PublicCase> result;
  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) async => result;
}

const _cases = [
  PublicCase(caseId: '1', fullName: 'Uno', country: 'US'),
  PublicCase(caseId: '2', fullName: 'Dos', country: 'US'),
];

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(1000, 1600)),
        child: Scaffold(body: child),
      ),
    );

Future<void> _pumpPage(
  WidgetTester t, {
  required bool hasSession,
  List<PublicCase> cases = _cases,
}) async {
  t.view.physicalSize = const Size(1000, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bloc = PortalBloc(repository: _Repo(cases));
  addTearDown(bloc.close);
  await t.pumpWidget(_app(
    BlocProvider.value(value: bloc, child: PortalPage(hasSession: hasSession)),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  group('PortalPage', () {
    testWidgets('shows the empty state when there are no cases', (t) async {
      await _pumpPage(t, hasSession: false, cases: const []);
      expect(find.byKey(const Key('portal-empty')), findsOneWidget);
      expect(find.byKey(const Key('portal-carousel')), findsNothing);
    });

    testWidgets('shows the carousel when there are cases', (t) async {
      await _pumpPage(t, hasSession: false);
      expect(find.byKey(const Key('portal-carousel')), findsOneWidget);
      expect(find.byKey(const Key('portal-empty')), findsNothing);
    });

    testWidgets('login and register entries show only without session', (t) async {
      await _pumpPage(t, hasSession: false);
      expect(find.byKey(const Key('portal-login')), findsOneWidget);
      expect(find.byKey(const Key('portal-register')), findsOneWidget);
    });

    testWidgets('login and register entries are hidden with a session', (t) async {
      await _pumpPage(t, hasSession: true);
      expect(find.byKey(const Key('portal-login')), findsNothing);
      expect(find.byKey(const Key('portal-register')), findsNothing);
    });

    testWidgets('null photo renders the placeholder in carousel items', (t) async {
      await _pumpPage(t, hasSession: true);
      expect(find.byKey(const Key('portal-photo-placeholder')), findsWidgets);
    });
  });
}
