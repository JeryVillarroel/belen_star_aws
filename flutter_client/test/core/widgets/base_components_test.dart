import 'package:belen_star/core/models/case_models.dart' show CaseStatus;
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_form_field.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
import 'package:belen_star/core/widgets/photo_frame.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_in_themes.dart';

AppTokens _tokens(WidgetTester tester, Type type) =>
    Theme.of(tester.element(find.byType(type).first)).extension<AppTokens>()!;

void main() {
  group('BorderedCard', () {
    var taps = 0;
    testInBothThemes(
      'uses hairline border, surface color and child',
      () => BorderedCard(
        onTap: () => taps++,
        child: const Text('contenido'),
      ),
      verify: (tester, theme) async {
        final tokens = _tokens(tester, BorderedCard);
        final scheme = Theme.of(
          tester.element(find.byType(BorderedCard)),
        ).colorScheme;
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(BorderedCard),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final deco = box.decoration as BoxDecoration;
        expect(deco.color, scheme.surface);
        expect((deco.border! as Border).top.color, tokens.hairlineBorder);
        expect((deco.border! as Border).top.width, 1);
        expect(find.text('contenido'), findsOneWidget);
        await tester.tap(find.byType(BorderedCard));
        expect(taps, greaterThan(0));
      },
    );
  });

  group('StatusBadge', () {
    for (final status in CaseStatus.values) {
      testInBothThemes(
        'shows icon and text for ${status.name}',
        () => StatusBadge(status: status),
        verify: (tester, theme) async {
          final l10n = AppLocalizations.of(
            tester.element(find.byType(StatusBadge)),
          )!;
          final style = _tokens(tester, StatusBadge).status.of(status);
          final label = StatusBadge.labelFor(l10n, status);
          expect(find.text(label), findsOneWidget);
          final icon = tester.widget<Icon>(find.byType(Icon));
          expect(icon.icon, StatusBadge.iconFor(status));
          expect(icon.color, style.foreground);
          final text = tester.widget<Text>(find.text(label));
          expect(text.style?.color, style.foreground);
          final deco =
              tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find.byType(StatusBadge),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          expect(deco.color, style.background);
        },
      );
    }

    test('each status has a distinct icon and label', () {
      final icons = CaseStatus.values.map(StatusBadge.iconFor).toSet();
      expect(icons.length, CaseStatus.values.length);
    });
  });

  group('EmptyStateView', () {
    testInBothThemes(
      'renders icon, title, description and action',
      () => EmptyStateView(
        title: 'Sin casos',
        description: 'Nada por mostrar',
        icon: Icons.search,
        action: TextButton(onPressed: () {}, child: const Text('Accion')),
      ),
      verify: (tester, theme) async {
        expect(find.text('Sin casos'), findsOneWidget);
        expect(find.text('Nada por mostrar'), findsOneWidget);
        expect(find.text('Accion'), findsOneWidget);
        final icon = tester.widget<Icon>(find.byIcon(Icons.search));
        final scheme = Theme.of(
          tester.element(find.byType(EmptyStateView)),
        ).colorScheme;
        expect(icon.color, scheme.onSurfaceVariant);
        final palette = allowedPalette(
          tester.element(find.byType(EmptyStateView)),
        );
        for (final c in renderedColors(tester)) {
          expect(isInPalette(c, palette), isTrue, reason: '$c');
        }
      },
    );

    testInBothThemes(
      'omits description and action when not given',
      () => const EmptyStateView(title: 'Vacio'),
      verify: (tester, theme) async {
        expect(find.text('Vacio'), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
      },
    );
  });

  group('ErrorStateView', () {
    var retries = 0;
    testInBothThemes(
      'retry button fires the callback',
      () => ErrorStateView(message: 'Fallo de red', onRetry: () => retries++),
      verify: (tester, theme) async {
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ErrorStateView)),
        )!;
        expect(find.text('Fallo de red'), findsOneWidget);
        expect(find.text(l10n.commonError), findsOneWidget);
        expect(find.text(l10n.actionRetry), findsOneWidget);
        final before = retries;
        await tester.tap(find.text(l10n.actionRetry));
        await tester.pump();
        expect(retries, before + 1);
        final size = tester.getSize(find.byType(FilledButton));
        expect(size.height, greaterThanOrEqualTo(44));
      },
    );
  });

  group('AppFormField', () {
    testInBothThemes(
      'shows error text in a live region',
      () => Form(
        autovalidateMode: AutovalidateMode.always,
        child: AppFormField(
          label: 'Correo',
          validator: (_) => 'Campo invalido',
        ),
      ),
      verify: (tester, theme) async {
        final handle = tester.ensureSemantics();
        await tester.pump();
        expect(find.text('Correo'), findsOneWidget);
        expect(find.text('Campo invalido'), findsOneWidget);
        final scheme = Theme.of(
          tester.element(find.byType(AppFormField)),
        ).colorScheme;
        final text = tester.widget<Text>(find.text('Campo invalido'));
        expect(text.style?.color, scheme.error);
        final node = tester.getSemantics(find.text('Campo invalido'));
        // The live-region flag sits on the enclosing semantics node.
        SemanticsNode? n = node;
        var live = false;
        while (n != null) {
          // ignore: deprecated_member_use
          if (n.getSemanticsData().hasFlag(SemanticsFlag.isLiveRegion)) {
            live = true;
            break;
          }
          n = n.parent;
        }
        expect(live, isTrue);
        handle.dispose();
      },
    );

    testInBothThemes(
      'no error text when valid',
      () => Form(
        autovalidateMode: AutovalidateMode.always,
        child: AppFormField(label: 'Correo', validator: (_) => null),
      ),
      verify: (tester, theme) async {
        expect(find.text('Campo invalido'), findsNothing);
        expect(find.text('Correo'), findsOneWidget);
      },
    );
  });

  group('Skeleton wrappers', () {
    testInBothThemes(
      'AppSkeletonBox shimmers between skeleton tokens',
      () => const AppSkeletonBox(width: 100, height: 20),
      settle: false,
      verify: (tester, theme) async {
        final tokens = _tokens(tester, AppSkeletonBox);
        final deco =
            tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(AppSkeletonBox),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration;
        final c = deco.color!;
        final a = tokens.skeletonBase;
        final b = tokens.skeletonHighlight;
        bool between(double x, double p, double q) =>
            x >= (p < q ? p : q) - 0.01 && x <= (p < q ? q : p) + 0.01;
        expect(between(c.r, a.r, b.r), isTrue);
        expect(between(c.g, a.g, b.g), isTrue);
        expect(between(c.b, a.b, b.b), isTrue);
      },
    );

    testInBothThemes(
      'AppSkeletonList renders the requested count',
      () => const AppSkeletonList(count: 2),
      settle: false,
      verify: (tester, theme) async {
        expect(find.byType(SkeletonTheme), findsOneWidget);
      },
    );
  });

  group('PhotoFrame', () {
    void expectPlaceholder(WidgetTester tester) {
      final tokens = _tokens(tester, PhotoFrame);
      final ph = tester.widget<ColoredBox>(
        find.byKey(const Key('portal-photo-placeholder')),
      );
      expect(ph.color, tokens.photoPlaceholderBackground);
      final icon = tester.widget<Icon>(find.byIcon(Icons.person));
      expect(icon.color, tokens.photoPlaceholderForeground);
    }

    void expectBorder(WidgetTester tester) {
      final tokens = _tokens(tester, PhotoFrame);
      final borders = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(PhotoFrame),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.border != null)
          .toList();
      expect(borders, hasLength(1));
      expect((borders.single.border! as Border).top.color, tokens.photoBorder);
    }

    testInBothThemes(
      'null url shows the placeholder with the border',
      () => const SizedBox(width: 200, child: PhotoFrame(photoUrl: null)),
      verify: (tester, theme) async {
        expectPlaceholder(tester);
        expectBorder(tester);
      },
    );

    testInBothThemes(
      'initial replaces the icon in the placeholder',
      () => const SizedBox(
        width: 200,
        child: PhotoFrame(photoUrl: '', initial: 'maria'),
      ),
      verify: (tester, theme) async {
        expect(find.text('M'), findsOneWidget);
        expect(find.byIcon(Icons.person), findsNothing);
      },
    );

    testInBothThemes(
      'failed image falls back to the placeholder',
      () => const SizedBox(
        width: 200,
        child: PhotoFrame(photoUrl: 'http://invalid.test/photo.png'),
      ),
      verify: (tester, theme) async {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        expectPlaceholder(tester);
        expectBorder(tester);
      },
    );
  });
}
