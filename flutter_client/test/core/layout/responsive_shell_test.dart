import 'package:belen_star/core/layout/responsive_shell.dart';
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _dests = [
  ShellDestination(icon: Icons.home, label: 'Home'),
  ShellDestination(icon: Icons.info_outline, label: 'Info', tooltip: 'Information hub'),
  ShellDestination(
      icon: Icons.favorite_border,
      label: 'About',
      tooltip: 'About the project',
      showInCompact: false,
      indented: true),
  ShellDestination(
      icon: Icons.mail_outline,
      label: 'Contact',
      tooltip: 'Contact us',
      showInCompact: false,
      indented: true),
];

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  int selected = 0,
  int? compactSelected,
  double textScale = 1,
  ValueChanged<int>? onSelected,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
          size: size, textScaler: TextScaler.linear(textScale)),
      child: ResponsiveShell(
        destinations: _dests,
        selectedIndex: selected,
        compactSelectedIndex: compactSelected,
        groupLabel: 'Info group',
        leading: (_) => const SizedBox(height: 24),
        compactAppBarTitle: (_) => const Text('Brand'),
        onDestinationSelected: onSelected ?? (_) {},
        child: const SizedBox(),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('bug condition exploration', _bugConditionExploration);
  group('preservation', _preservation);
  testWidgets('compact shows only showInCompact entries and maps tap index',
      (tester) async {
    int? tapped;
    await _pump(tester,
        size: const Size(400, 800), onSelected: (i) => tapped = i);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Home')), findsOneWidget);
    expect(find.text('Info'), findsOneWidget);
    expect(find.text('About'), findsNothing);
    expect(find.text('Contact'), findsNothing);

    await tester.tap(find.text('Info'));
    expect(tapped, 1);
  });

  testWidgets('compact selection uses compactSelectedIndex', (tester) async {
    await _pump(tester,
        size: const Size(400, 800), selected: 2, compactSelected: 1);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 1);
  });

  testWidgets('expanded shows all entries, indent, tooltip and selection',
      (tester) async {
    await _pump(tester, size: const Size(1400, 900), selected: 2);
    for (final l in ['Home', 'Info', 'About', 'Contact']) {
      expect(find.text(l), findsOneWidget);
    }
    final drawer = tester.widget<NavigationDrawer>(find.byType(NavigationDrawer));
    expect(drawer.selectedIndex, 2);

    final homeX = tester.getTopLeft(find.byIcon(Icons.home)).dx;
    final aboutX = tester.getTopLeft(find.byIcon(Icons.favorite_border)).dx;
    expect(aboutX - homeX, 16);

    expect(find.byTooltip('About the project'), findsOneWidget);
    expect(find.byTooltip('Information hub'), findsOneWidget);
  });

  testWidgets('medium rail shows all entries, small indented icon, tooltip',
      (tester) async {
    await _pump(tester, size: const Size(800, 900), selected: 3);
    for (final l in ['Home', 'Info', 'About', 'Contact']) {
      expect(find.text(l), findsOneWidget);
    }
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 3);
    expect(tester.widget<Icon>(find.byIcon(Icons.favorite_border)).size, 20);
    expect(tester.widget<Icon>(find.byIcon(Icons.home)).size, 24);
    expect(find.byTooltip('Contact us'), findsOneWidget);
  });

  testWidgets('200% text scale on a short viewport reaches the last entry',
      (tester) async {
    for (final w in [800.0, 1400.0]) {
      await _pump(tester, size: Size(w, 200), textScale: 2);
      await tester.scrollUntilVisible(
        find.text('Contact'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Contact'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}

// Feature: side-menu-information-label-and-corner-fix
// Property 1: Bug Condition - subtitulo de grupo legible y esquina recta.
// **Validates: Requirements 1.1, 1.2, 1.3**
//
// Dominio finito (tema x idioma), por eso se enumera completo en lugar de
// generar valores aleatorios; glados no ofrece testWidgets.
void _bugConditionExploration() {
  const labels = {'es': 'Información', 'en': 'Information'};

  testWidgets(
    'expanded side menu: group label +1pt, white in Light, square bottom-end corner',
    (tester) async {
      final counterexamples = <String>[];
      for (final brightness in Brightness.values) {
        for (final lang in labels.keys) {
          const size = Size(1400, 900);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          final theme = ThemeData(brightness: brightness, useMaterial3: true);
          await tester.pumpWidget(MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(size: size),
              child: ResponsiveShell(
                destinations: _dests,
                selectedIndex: 0,
                groupLabel: labels[lang],
                leading: (_) => const SizedBox(height: 24),
                onDestinationSelected: (_) {},
                child: const SizedBox(),
              ),
            ),
          ));
          await tester.pumpAndSettle();

          final tag = '${brightness.name}/$lang';
          final text = tester.widget<Text>(
              find.text(labels[lang]!.toUpperCase()));
          final style = text.style!;
          final base = Theme.of(tester.element(find.byType(ResponsiveShell)))
              .textTheme
              .labelSmall!
              .fontSize!;

          // Req 1.1 / 2.1: tamano = labelSmall + 1.
          if (style.fontSize != base + 1) {
            counterexamples.add(
                '[$tag] fontSize = ${style.fontSize}, esperado ${base + 1}');
          }
          // Req 1.2 / 2.2: blanco en Light.
          if (brightness == Brightness.light &&
              style.color != Colors.white) {
            counterexamples.add(
                '[$tag] color = ${style.color}, esperado blanco (onSurfaceVariant = ${theme.colorScheme.onSurfaceVariant})');
          }
          // Req 1.3 / 2.3: esquina inferior derecha recta.
          final material = tester.widget<Material>(find
              .descendant(
                  of: find.byType(NavigationDrawer),
                  matching: find.byType(Material))
              .first);
          final shape = material.shape;
          Radius? br;
          if (shape is RoundedRectangleBorder) {
            br = shape.borderRadius.resolve(TextDirection.ltr).bottomRight;
          }
          if (br == null || br != Radius.zero) {
            counterexamples.add(
                '[$tag] drawer bottom-right radius = ${br ?? 'forma ${shape.runtimeType}'}, esperado 0');
          }
        }
      }
      addTearDown(tester.view.reset);
      expect(counterexamples, isEmpty,
          reason: 'Contraejemplos:\n${counterexamples.join('\n')}');
    },
  );
}


// Feature: side-menu-information-label-and-corner-fix
// Property 2: Preservation - resto del menu lateral sin cambios.
// **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5**
//
// Dominio finito (tema x idioma x breakpoint): se enumera completo porque
// glados no ofrece testWidgets.
void _preservation() {
  const labels = {'es': 'Información', 'en': 'Information'};
  const trailingKey = Key('trailing-zone');

  Future<void> pumpThemed(
    WidgetTester tester, {
    required Size size,
    required ThemeData theme,
    String? groupLabel,
    bool withTrailing = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: ResponsiveShell(
          destinations: _dests,
          selectedIndex: 0,
          groupLabel: groupLabel,
          leading: (_) => const SizedBox(height: 24),
          compactAppBarTitle: (_) => const Text('Brand'),
          trailing:
              withTrailing ? (_) => const SizedBox(key: trailingKey, height: 24) : null,
          onDestinationSelected: (_) {},
          child: const SizedBox(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final themes = {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  };

  testWidgets('Dark: subtitle color stays onSurfaceVariant; text uppercase es/en',
      (tester) async {
    for (final lang in labels.keys) {
      await pumpThemed(tester,
          size: const Size(1400, 900),
          theme: themes['dark']!,
          groupLabel: labels[lang]);
      final finder = find.text(labels[lang]!.toUpperCase());
      expect(finder, findsOneWidget, reason: lang);
      final style = tester.widget<Text>(finder).style!;
      // El subtitulo se construye con el contexto del shell (fuera de
      // NavSurfaceScope): usa el onSurfaceVariant del tema ambiente.
      final ambient =
          Theme.of(tester.element(find.byType(ResponsiveShell)));
      expect(style.color, ambient.colorScheme.onSurfaceVariant, reason: lang);
      expect(style.color, themes['dark']!.colorScheme.onSurfaceVariant,
          reason: lang);
      expect(style.letterSpacing, 0.8, reason: lang);
    }
  });

  testWidgets('subtitle uppercase and header semantics in both themes',
      (tester) async {
    final handle = tester.ensureSemantics();
    for (final entry in themes.entries) {
      for (final lang in labels.keys) {
        await pumpThemed(tester,
            size: const Size(1400, 900),
            theme: entry.value,
            groupLabel: labels[lang]);
        final tag = '${entry.key}/$lang';
        expect(find.text(labels[lang]!.toUpperCase()), findsOneWidget,
            reason: tag);
        final header = find.byWidgetPredicate((w) =>
            w is Semantics &&
            w.properties.header == true &&
            w.properties.label == labels[lang]);
        expect(header, findsOneWidget, reason: tag);
        final data = tester.getSemantics(header);
        expect(data.label, labels[lang], reason: tag);
        expect(data.flagsCollection.isHeader, isTrue, reason: tag);
      }
    }
    handle.dispose();
  });

  testWidgets('compact and medium: no subtitle, no NavigationDrawer',
      (tester) async {
    for (final entry in themes.entries) {
      for (final lang in labels.keys) {
        for (final size in const [Size(400, 800), Size(800, 900)]) {
          final compact = size.width < 600;
          await pumpThemed(tester,
              size: size, theme: entry.value, groupLabel: labels[lang]);
          final tag = '${entry.key}/$lang/${size.width}';
          expect(find.byType(NavigationDrawer), findsNothing, reason: tag);
          expect(find.text(labels[lang]!.toUpperCase()), findsNothing,
              reason: tag);
          expect(find.text(labels[lang]!), findsNothing, reason: tag);
          expect(find.byType(NavigationBar),
              compact ? findsOneWidget : findsNothing,
              reason: tag);
          expect(find.byType(NavigationRail),
              compact ? findsNothing : findsOneWidget,
              reason: tag);
        }
      }
    }
  });

  testWidgets('expanded: pinned trailing zone on navSurface, 1 px separator',
      (tester) async {
    for (final entry in themes.entries) {
      await pumpThemed(tester,
          size: const Size(1400, 900),
          theme: entry.value,
          groupLabel: 'Information',
          withTrailing: true);
      final tag = entry.key;
      final tokens = entry.value.extension<AppTokens>()!;

      final box = find.ancestor(
          of: find.byKey(trailingKey), matching: find.byType(ColoredBox));
      expect(
          tester
              .widgetList<ColoredBox>(box)
              .any((b) => b.color == tokens.navSurface),
          isTrue,
          reason: tag);
      // Fuera del NavigationDrawer: zona fija.
      expect(
          find.descendant(
              of: find.byType(NavigationDrawer),
              matching: find.byKey(trailingKey)),
          findsNothing,
          reason: tag);

      final separators = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .where((d) {
        final dec = d.decoration;
        if (dec is! BoxDecoration) return false;
        final b = dec.border;
        return b is BorderDirectional &&
            b.end.width == 1 &&
            b.end.color == tokens.navDivider;
      });
      expect(separators, isNotEmpty, reason: tag);
    }
  });

  testWidgets('groupLabel null draws no subtitle', (tester) async {
    for (final entry in themes.entries) {
      await pumpThemed(tester,
          size: const Size(1400, 900), theme: entry.value, groupLabel: null);
      expect(find.byType(NavigationDrawer), findsOneWidget);
      expect(
          find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.header == true),
          findsNothing,
          reason: entry.key);
      expect(
          find.descendant(
              of: find.byType(NavigationDrawer),
              matching: find.byType(Divider)),
          findsNothing,
          reason: entry.key);
    }
  });
}
