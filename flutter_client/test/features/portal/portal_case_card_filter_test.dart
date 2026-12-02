import 'dart:async';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/photo_frame.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_in_themes.dart';

class _Repo implements PortalRepository {
  _Repo(this._handler);
  final Future<List<PublicCase>> Function(int call) _handler;
  final List<String?> countries = <String?>[];
  int calls = 0;

  @override
  Future<List<PublicCase>> fetch({
    double? lat,
    double? lon,
    required int limit,
    String? country,
  }) {
    countries.add(country);
    return _handler(++calls);
  }
}

final DateTime _seen = DateTime.utc(2024, 5, 3, 14, 30);

PublicCase _full({String? photoUrl, String? status = 'ACTIVO'}) => PublicCase(
  caseId: 'c1',
  fullName: 'Maria Lopez',
  age: 34,
  gender: 'F',
  photoUrl: photoUrl,
  lastSeenAddress: 'Calle Falsa 123',
  status: status,
  lastSeenAt: _seen,
  distanceKm: 3.44,
  country: 'US',
);

const List<PublicCase> _mixed = <PublicCase>[
  PublicCase(caseId: '1', fullName: 'Uno', country: 'US'),
  PublicCase(caseId: '2', fullName: 'Dos', country: 'BO'),
  PublicCase(caseId: '3', fullName: 'Tres', country: 'US'),
  PublicCase(caseId: '4', fullName: 'Cuatro', country: 'BO'),
];

AppTokens _tokens(WidgetTester t, Finder f) =>
    Theme.of(t.element(f.first)).extension<AppTokens>()!;

/// The 1 px border color drawn by the PhotoFrame overlay.
Color _photoFrameBorder(WidgetTester t) {
  final Finder boxes = find.descendant(
    of: find.byType(PhotoFrame).first,
    matching: find.byType(DecoratedBox),
  );
  for (final DecoratedBox b in t.widgetList<DecoratedBox>(boxes)) {
    final Decoration d = b.decoration;
    if (d is BoxDecoration && d.border is Border) {
      return (d.border! as Border).top.color;
    }
  }
  fail('PhotoFrame border not found');
}

Widget _card(PublicCase c, {bool distance = false}) => SizedBox(
  width: 320,
  height: 440,
  child: distance
      ? SingleChildScrollView(child: CaseFacts(item: c, showDistance: true))
      : PortalCarouselItem(item: c, photoWidth: 320),
);

void _forBothThemes(
  String name,
  Future<void> Function(WidgetTester t, ThemeCase theme) body,
) {
  for (final ThemeCase theme in ThemeCase.values) {
    testWidgets('$name (${theme.name})', (WidgetTester t) => body(t, theme));
  }
}

Future<void> _pumpWidget(
  WidgetTester t,
  ThemeCase theme,
  Widget child, {
  Size size = const Size(400, 900),
  List<BlocProvider> providers = const [],
  bool settle = true,
}) async {
  await pumpInTheme(
    t,
    child,
    mode: theme.mode,
    size: size,
    locale: const Locale('en'),
    providers: providers,
    settle: settle,
    platform: theme.brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark,
  );
  expect(t.takeException(), isNull);
}

Future<PortalBloc> _pumpPage(
  WidgetTester t,
  ThemeCase theme,
  _Repo repo, {
  bool settle = true,
}) async {
  final PortalBloc bloc = PortalBloc(repository: repo);
  addTearDown(bloc.close);
  await _pumpWidget(
    t,
    theme,
    const PortalPage(hasSession: false),
    size: const Size(900, 1600),
    providers: <BlocProvider>[BlocProvider<PortalBloc>.value(value: bloc)],
    settle: settle,
  );
  if (settle) await t.pump(const Duration(milliseconds: 500));
  expect(t.takeException(), isNull);
  return bloc;
}

void main() {
  group('Case_Card', () {
    _forBothThemes('shows the public fields in a BorderedCard', (t, theme) async {
      await _pumpWidget(t, theme, _card(_full()));
      expect(find.byType(BorderedCard), findsOneWidget);
      expect(find.byType(PhotoFrame), findsOneWidget);
      expect(find.text('Maria Lopez'), findsOneWidget);
      expect(find.text('34 years old'), findsOneWidget);
      expect(find.textContaining('Calle Falsa 123'), findsOneWidget);
      expect(find.textContaining('Last seen:'), findsOneWidget);
      expect(find.byType(StatusBadge), findsOneWidget);
      // Private fields are not part of PublicCase nor rendered.
      expect(find.textContaining('Gender'), findsNothing);
      expect(find.textContaining('@'), findsNothing);
    });

    _forBothThemes('without a photo shows the initial on the token placeholder',
        (t, theme) async {
      await _pumpWidget(t, theme, _card(_full()));
      final Finder ph = find.byKey(const Key('portal-photo-placeholder'));
      expect(ph, findsOneWidget);
      expect(find.descendant(of: ph, matching: find.text('M')), findsOneWidget);
      final AppTokens tokens = _tokens(t, ph);
      expect(t.widget<ColoredBox>(ph).color, tokens.photoPlaceholderBackground);
      expect(_photoFrameBorder(t), tokens.photoBorder);
    });

    _forBothThemes('with a photo the PhotoFrame border equals photoBorder',
        (t, theme) async {
      await _pumpWidget(
        t,
        theme,
        _card(_full(photoUrl: 'http://example.invalid/p.png')),
      );
      final AppTokens tokens = _tokens(t, find.byType(PhotoFrame));
      expect(_photoFrameBorder(t), tokens.photoBorder);
      // The failed network image falls back to the themed placeholder.
      final Finder ph = find.byKey(const Key('portal-photo-placeholder'));
      if (ph.evaluate().isNotEmpty) {
        expect(
          t.widget<ColoredBox>(ph).color,
          tokens.photoPlaceholderBackground,
        );
      } else {
        expect(find.byType(Image), findsOneWidget);
      }
    });

    _forBothThemes('StatusBadge colors equal AppTokens.status', (t, theme) async {
      for (final CaseStatus s in CaseStatus.values) {
        await _pumpWidget(t, theme, _card(_full(status: s.wire)));
        final Finder badge = find.byType(StatusBadge);
        final style = _tokens(t, badge).status.of(s);
        final DecoratedBox box = t.widget<DecoratedBox>(
          find.descendant(of: badge, matching: find.byType(DecoratedBox)).first,
        );
        final BoxDecoration d = box.decoration as BoxDecoration;
        expect(d.color, style.background, reason: s.name);
        expect((d.border! as Border).top.color, style.border, reason: s.name);
        expect(
          t.widget<Icon>(find.descendant(of: badge, matching: find.byType(Icon))).color,
          style.foreground,
          reason: s.name,
        );
        expect(
          t.widget<Text>(find.descendant(of: badge, matching: find.byType(Text))).style?.color,
          style.foreground,
          reason: s.name,
        );
      }
    });

    _forBothThemes('rendered colors come from the active theme', (t, theme) async {
      await _pumpWidget(t, theme, _card(_full()));
      final Set<Color> palette = allowedPalette(t.element(find.byType(BorderedCard)));
      for (final Color c in renderedColors(t)) {
        expect(isInPalette(c, palette), isTrue, reason: 'Off-theme color $c');
      }
    });

    _forBothThemes('distance uses one decimal and km', (t, theme) async {
      await _pumpWidget(t, theme, _card(_full(), distance: true));
      expect(find.text('3.4 km away'), findsOneWidget);
    });

    _forBothThemes('distance is omitted when absent', (t, theme) async {
      await _pumpWidget(
        t,
        theme,
        _card(const PublicCase(caseId: 'x', fullName: 'Ana'), distance: true),
      );
      expect(find.textContaining('away'), findsNothing);
      expect(find.byType(StatusBadge), findsNothing);
    });

    _forBothThemes('is a single semantics node labeled with the name',
        (t, theme) async {
      final SemanticsHandle handle = t.ensureSemantics();
      await _pumpWidget(t, theme, _card(_full()));
      final SemanticsNode node = t.getSemantics(find.byType(PortalCarouselItem));
      expect(node.label, contains('Maria Lopez'));
      // Descendants are excluded, so the card is exposed as one node.
      final List<SemanticsNode> children = <SemanticsNode>[];
      node.visitChildren((SemanticsNode n) {
        children.add(n);
        return true;
      });
      expect(children, isEmpty);
      handle.dispose();
    });

    _forBothThemes('carousel item is tappable and selects its case', (t, theme) async {
      final List<PublicCase> selected = <PublicCase>[];
      await _pumpWidget(
        t,
        theme,
        PortalCarouselView(cases: _mixed, onSelect: selected.add),
      );
      await t.tap(find.byType(PortalCarouselItem).first, warnIfMissed: false);
      await t.pump();
      expect(selected.single.caseId, '1');
    });
  });

  group('Public case detail', () {
    _forBothThemes('shows an enlarged PhotoFrame and the facts', (t, theme) async {
      final _Repo repo = _Repo((_) async => <PublicCase>[_full()]);
      final PortalBloc bloc = PortalBloc(repository: repo);
      addTearDown(bloc.close);
      await _pumpWidget(
        t,
        theme,
        const PortalCaseDetailPage(caseId: 'c1', hasSession: false),
        size: const Size(900, 1600),
        providers: <BlocProvider>[BlocProvider<PortalBloc>.value(value: bloc)],
      );
      expect(find.byType(PhotoFrame), findsOneWidget);
      expect(find.text('Maria Lopez'), findsOneWidget);
      expect(find.byKey(const Key('portal-report-sighting')), findsOneWidget);
      final AppTokens tokens = _tokens(t, find.byType(PhotoFrame));
      expect(_photoFrameBorder(t), tokens.photoBorder);
      expect(
        t.widget<ColoredBox>(find.byKey(const Key('portal-photo-placeholder'))).color,
        tokens.photoPlaceholderBackground,
      );
    });

    _forBothThemes('missing case shows portal-detail-missing', (t, theme) async {
      final _Repo repo = _Repo((_) async => <PublicCase>[_full()]);
      final PortalBloc bloc = PortalBloc(repository: repo);
      addTearDown(bloc.close);
      await _pumpWidget(
        t,
        theme,
        const PortalCaseDetailPage(caseId: 'nope', hasSession: false),
        size: const Size(900, 1600),
        providers: <BlocProvider>[BlocProvider<PortalBloc>.value(value: bloc)],
      );
      expect(find.byKey(const Key('portal-detail-missing')), findsOneWidget);
    });
  });

  group('Portal country filter', () {
    _forBothThemes('exposes only a country control', (t, theme) async {
      await _pumpPage(t, theme, _Repo((_) async => _mixed));
      expect(find.byType(CountryFilter), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byType(SearchBar), findsNothing);
      expect(find.byKey(ValueKey<String>('portal-country-filter-$defaultCountryCode')),
          findsOneWidget);
    });

    _forBothThemes('selecting a country dispatches PortalCountrySelected',
        (t, theme) async {
      final _Repo repo = _Repo((_) async => _mixed);
      final PortalBloc bloc = await _pumpPage(t, theme, repo);
      expect(defaultCountryCode, isNot('BO'));

      await t.tap(find.byType(DropdownButtonFormField<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Bolivia').last);
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 500));

      expect(bloc.state.selectedCountry, 'BO');
      expect(repo.countries.last, 'BO');
      expect(find.byKey(const ValueKey<String>('portal-country-filter-BO')),
          findsOneWidget);
    });

    _forBothThemes('carousel items equal filterByCountry', (t, theme) async {
      for (final String country in <String>['US', 'BO']) {
        final PortalBloc bloc = PortalBloc(repository: _Repo((_) async => _mixed));
        addTearDown(bloc.close);
        bloc.add(PortalCountrySelected(country == defaultCountryCode ? 'BO' : country));
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        if (country == defaultCountryCode) bloc.add(PortalCountrySelected(country));
        await _pumpWidget(
          t,
          theme,
          const PortalPage(hasSession: true),
          size: const Size(900, 1600),
          providers: <BlocProvider>[BlocProvider<PortalBloc>.value(value: bloc)],
        );
        await t.pump(const Duration(milliseconds: 500));
        final List<PublicCase> expected = filterByCountry(_mixed, bloc.state.selectedCountry);
        final CarouselView view = t.widget<CarouselView>(find.byType(CarouselView));
        expect(view.children.length, expected.length);
        expect(
          t.widgetList<PortalCarouselItem>(find.byType(PortalCarouselItem, skipOffstage: false))
              .map((w) => w.item.caseId)
              .toList(),
          expected.map((c) => c.caseId).toList(),
        );
      }
    });
  });

  group('Portal states', () {
    _forBothThemes('loading shows card-shaped skeletons', (t, theme) async {
      final Completer<List<PublicCase>> c = Completer<List<PublicCase>>();
      await _pumpPage(t, theme, _Repo((_) => c.future), settle: false);
      expect(find.byType(AppSkeletonList), findsOneWidget);
      expect(find.byType(CarouselView), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      c.complete(const <PublicCase>[]);
      await t.pump();
    });

    _forBothThemes('empty shows portal-empty with the country message',
        (t, theme) async {
      await _pumpPage(t, theme, _Repo((_) async => const <PublicCase>[]));
      expect(find.byKey(const Key('portal-empty')), findsOneWidget);
      expect(find.textContaining('There are no active cases'), findsOneWidget);
      expect(find.byType(CarouselView), findsNothing);
    });

    _forBothThemes('error shows portal-error and retry re-requests',
        (t, theme) async {
      final _Repo repo = _Repo((int call) async {
        if (call == 1) throw const UnknownFailure();
        return _mixed;
      });
      await _pumpPage(t, theme, repo);
      expect(find.byKey(const Key('portal-error')), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(repo.calls, 2);
      expect(find.byKey(const Key('portal-error')), findsNothing);
      expect(t.takeException(), isNull);
    });
  });
}
