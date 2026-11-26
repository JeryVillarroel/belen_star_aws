import 'package:belen_star/core/layout/responsive_shell.dart';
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
