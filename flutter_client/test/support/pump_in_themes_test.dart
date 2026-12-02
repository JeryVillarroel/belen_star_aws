import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pump_in_themes.dart';

void main() {
  testInBothThemes(
    'text and card render with theme palette',
    () => const Card(child: Text('Hola')),
    verify: (tester, theme) async {
      final context = tester.element(find.byType(Card));
      expect(Theme.of(context).brightness, theme.brightness);
      final palette = allowedPalette(context);
      final rendered = renderedColors(tester);
      expect(rendered, isNotEmpty);
      expect(
        rendered.where((c) => !isInPalette(c, palette)),
        isEmpty,
        reason: 'colors outside palette',
      );
    },
  );

  testWidgets('renderedColors flags a literal color', (tester) async {
    await pumpInTheme(
      tester,
      const Text('x', style: TextStyle(color: Color(0xFF123456))),
      mode: ThemeMode.dark,
    );
    final palette = allowedPalette(tester.element(find.byType(Text)));
    final rendered = renderedColors(tester);
    expect(rendered, contains(const Color(0xFF123456)));
    expect(isInPalette(const Color(0xFF123456), palette), isFalse);
  });

  testWidgets('explicit mode wins over platform brightness', (tester) async {
    await pumpInTheme(
      tester,
      const SizedBox(),
      mode: ThemeMode.light,
      platform: Brightness.dark,
    );
    final context = tester.element(find.byType(SizedBox));
    expect(Theme.of(context).brightness, Brightness.light);
  });

  testWidgets('a RenderFlex overflow is reported', (tester) async {
    await pumpInTheme(
      tester,
      const Row(children: [SizedBox(width: 1000, height: 10)]),
      mode: ThemeMode.light,
    );
    expect(tester.takeException(), isNotNull);
  });
}
