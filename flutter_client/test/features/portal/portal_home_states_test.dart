import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _Repo implements PortalRepository {
  _Repo(this._handler);
  final Future<List<PublicCase>> Function(int call) _handler;
  int calls = 0;
  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) =>
      _handler(++calls);
}

const _cases = [
  PublicCase(caseId: '1', fullName: 'Uno', country: 'US'),
  PublicCase(caseId: '2', fullName: 'Dos', country: 'US'),
  PublicCase(caseId: '3', fullName: 'Tres', country: 'US'),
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
  WidgetTester t,
  _Repo repo, {
  bool hasSession = false,
  bool settle = true,
}) async {
  t.view.physicalSize = const Size(1000, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bloc = PortalBloc(repository: repo);
  addTearDown(bloc.close);
  await t.pumpWidget(_app(
    BlocProvider.value(value: bloc, child: PortalPage(hasSession: hasSession)),
  ));
  await t.pump();
  if (settle) await t.pump(const Duration(milliseconds: 500));
}

void _expectNoRemovedControls() {
  expect(find.byKey(const Key('portal-limit')), findsNothing);
  expect(find.byKey(const Key('portal-refresh')), findsNothing);
  expect(find.byType(RefreshIndicator), findsNothing);
  expect(find.textContaining('distance', findRichText: true), findsNothing);
}

void main() {
  group('PortalPage states', () {
    testWidgets('loading shows the skeleton and no carousel', (t) async {
      final completer = Completer<List<PublicCase>>();
      await _pumpPage(t, _Repo((_) => completer.future), settle: false);
      expect(find.byType(SkeletonList), findsOneWidget);
      expect(find.byType(CarouselView), findsNothing);
      _expectNoRemovedControls();
      completer.complete(const []);
      await t.pump();
    });

    testWidgets('empty shows the empty message', (t) async {
      await _pumpPage(t, _Repo((_) async => const []));
      expect(find.byKey(const Key('portal-empty')), findsOneWidget);
      expect(find.byType(CarouselView), findsNothing);
      expect(find.byType(SkeletonList), findsNothing);
      _expectNoRemovedControls();
    });

    testWidgets('failure shows the message and retry re-requests', (t) async {
      final repo = _Repo((call) async {
        if (call == 1) throw Exception('boom');
        return _cases;
      });
      await _pumpPage(t, repo);
      expect(find.byKey(const Key('portal-error')), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(repo.calls, 1);

      await t.tap(find.text('Retry'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));

      expect(repo.calls, 2);
      expect(find.byKey(const Key('portal-error')), findsNothing);
      expect(find.byType(CarouselView), findsOneWidget);
    });

    testWidgets('loaded renders a CarouselView with one item per case and no removed controls',
        (t) async {
      await _pumpPage(t, _Repo((_) async => _cases));
      final carousel = t.widget<CarouselView>(find.byType(CarouselView));
      expect(carousel.children.length, _cases.length);
      _expectNoRemovedControls();
    });

    testWidgets('login and register show only without a session', (t) async {
      await _pumpPage(t, _Repo((_) async => _cases));
      expect(find.byKey(const Key('portal-login')), findsOneWidget);
      expect(find.byKey(const Key('portal-register')), findsOneWidget);
    });

    testWidgets('login and register are hidden with a session', (t) async {
      await _pumpPage(t, _Repo((_) async => _cases), hasSession: true);
      expect(find.byKey(const Key('portal-login')), findsNothing);
      expect(find.byKey(const Key('portal-register')), findsNothing);
    });

    testWidgets('guide link is shown', (t) async {
      await _pumpPage(t, _Repo((_) async => _cases), hasSession: true);
      expect(find.byKey(const Key('portal-guide-link')), findsOneWidget);
    });
  });
}
