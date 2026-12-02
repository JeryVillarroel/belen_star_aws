import 'package:belen_star/core/models/case_models.dart' show CaseStatus;
import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

/// The two themes every Redesigned_Surface must render in (Req 19.11).
enum ThemeCase {
  light(ThemeMode.light, Brightness.light),
  dark(ThemeMode.dark, Brightness.dark);

  const ThemeCase(this.mode, this.brightness);

  final ThemeMode mode;
  final Brightness brightness;
}

/// Pumps [child] inside a [MaterialApp] using `AppTheme.light()`/`dark()`,
/// the app localizations (es/en), a sized view, a text scale, an optional
/// platform brightness and the given blocs, then settles.
///
/// Set [settle] to false for surfaces with endless animations (shimmer);
/// a single frame is pumped instead.
Future<void> pumpInTheme(
  WidgetTester tester,
  Widget child, {
  required ThemeMode mode,
  Size size = const Size(360, 800),
  double textScale = 1.0,
  Brightness platform = Brightness.light,
  List<BlocProvider> providers = const [],
  Locale locale = const Locale('es'),
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  tester.platformDispatcher.platformBrightnessTestValue = platform;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

  Widget app = MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    locale: locale,
    supportedLocales: const [Locale('es'), Locale('en')],
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    debugShowCheckedModeBanner: false,
    builder: (context, home) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(size: size, textScaler: TextScaler.linear(textScale)),
      child: home!,
    ),
    home: Scaffold(body: child),
  );
  if (providers.isNotEmpty) {
    app = MultiBlocProvider(providers: providers, child: app);
  }

  await tester.pumpWidget(app);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// Registers one `testWidgets` per [ThemeCase]. After pumping the widget
/// from [build], asserts that no exception (including any `RenderFlex`
/// overflow) was reported, then runs the optional [verify].
void testInBothThemes(
  String name,
  Widget Function() build, {
  Size size = const Size(360, 800),
  double textScale = 1.0,
  Brightness? platform,
  List<BlocProvider> Function()? providers,
  bool settle = true,
  Future<void> Function(WidgetTester tester, ThemeCase theme)? verify,
}) {
  for (final theme in ThemeCase.values) {
    testWidgets('$name (${theme.name})', (tester) async {
      await pumpInTheme(
        tester,
        build(),
        mode: theme.mode,
        size: size,
        textScale: textScale,
        // Opposite platform brightness proves the explicit mode wins.
        platform:
            platform ??
            (theme.brightness == Brightness.dark
                ? Brightness.light
                : Brightness.dark),
        providers: providers?.call() ?? const [],
        settle: settle,
      );
      final error = tester.takeException();
      expect(error, isNull, reason: 'Exception or overflow: $error');
      if (verify != null) await verify(tester, theme);
    });
  }
}

/// Every resolved color found in the rendered tree: `Text`/`Icon` colors,
/// `DecoratedBox`, `Material` and `Ink` colors and decorations, and border
/// sides. Colors are returned as painted, including alpha.
Set<Color> renderedColors(WidgetTester tester) {
  final colors = <Color>{};

  void addSide(BorderSide side) {
    if (side.style != BorderStyle.none) colors.add(side.color);
  }

  void addBorder(BoxBorder? border) {
    if (border == null) return;
    if (border is Border) {
      for (final s in [border.top, border.right, border.bottom, border.left]) {
        addSide(s);
      }
    } else if (border is BorderDirectional) {
      for (final s in [border.top, border.end, border.bottom, border.start]) {
        addSide(s);
      }
    }
  }

  void addShape(ShapeBorder? shape) {
    if (shape is OutlinedBorder) addSide(shape.side);
  }

  void addDecoration(Decoration? d) {
    if (d is BoxDecoration) {
      if (d.color != null) colors.add(d.color!);
      addBorder(d.border);
      d.gradient?.colors.forEach(colors.add);
      for (final s in d.boxShadow ?? const <BoxShadow>[]) {
        colors.add(s.color);
      }
    } else if (d is ShapeDecoration) {
      if (d.color != null) colors.add(d.color!);
      addShape(d.shape);
    }
  }

  void addSpan(InlineSpan span) {
    if (span is TextSpan) {
      final c = span.style?.color;
      if (c != null) colors.add(c);
      span.children?.forEach(addSpan);
    }
  }

  for (final element in tester.allElements) {
    final w = element.widget;
    if (w is RichText) {
      addSpan(w.text);
    } else if (w is Icon) {
      final c = w.color ?? IconTheme.of(element).color;
      if (c != null) colors.add(c);
    } else if (w is DecoratedBox) {
      addDecoration(w.decoration);
    } else if (w is Material) {
      if (w.color != null) colors.add(w.color!);
      addShape(w.shape);
    } else if (w is Ink) {
      addDecoration(w.decoration);
    }
  }
  return colors;
}

/// Colors the active theme allows: the `ColorScheme`, `AppTokens`,
/// component-theme colors, `Colors.transparent`, and (by comparison on RGB)
/// every alpha variant. Compare with [isInPalette].
Set<Color> allowedPalette(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final tokens = theme.extension<AppTokens>()!;
  final colors = <Color?>{
    Colors.transparent,
    scheme.primary,
    scheme.onPrimary,
    scheme.primaryContainer,
    scheme.onPrimaryContainer,
    scheme.secondary,
    scheme.onSecondary,
    scheme.secondaryContainer,
    scheme.onSecondaryContainer,
    scheme.tertiary,
    scheme.onTertiary,
    scheme.tertiaryContainer,
    scheme.onTertiaryContainer,
    scheme.error,
    scheme.onError,
    scheme.errorContainer,
    scheme.onErrorContainer,
    scheme.surface,
    scheme.onSurface,
    scheme.onSurfaceVariant,
    scheme.surfaceContainerHighest,
    scheme.surfaceContainerHigh,
    scheme.surfaceContainer,
    scheme.surfaceContainerLow,
    scheme.surfaceContainerLowest,
    scheme.surfaceTint,
    scheme.outline,
    scheme.outlineVariant,
    scheme.shadow,
    scheme.scrim,
    scheme.inverseSurface,
    scheme.onInverseSurface,
    scheme.inversePrimary,
    theme.scaffoldBackgroundColor,
    theme.canvasColor,
    theme.cardColor,
    theme.dividerColor,
    theme.focusColor,
    theme.hoverColor,
    theme.highlightColor,
    theme.splashColor,
    theme.disabledColor,
    tokens.hairlineBorder,
    tokens.focusRing,
    tokens.hoverOverlay,
    tokens.controlBorder,
    tokens.skeletonBase,
    tokens.skeletonHighlight,
    tokens.photoBorder,
    tokens.photoPlaceholderBackground,
    tokens.photoPlaceholderForeground,
    tokens.mapOverlaySurface,
    tokens.onMapOverlay,
    tokens.mapOverlayBorder,
    // Requirement 20.3 to 20.6: navigation surface tokens.
    tokens.navSurface,
    tokens.onNavSurface,
    tokens.onNavSurfaceMuted,
    tokens.onNavSelected,
    tokens.navDivider,
    tokens.navIndicator,
    tokens.navIndicatorBar,
    tokens.navHoverOverlay,
    tokens.navLogoPlate,
    for (final s in CaseStatus.values) ...[
      tokens.status.of(s).background,
      tokens.status.of(s).foreground,
      tokens.status.of(s).border,
    ],
    for (final style in [
      tokens.display,
      tokens.title,
      tokens.subtitle,
      tokens.body,
      tokens.label,
      tokens.caption,
    ])
      style.color,
    theme.appBarTheme.backgroundColor,
    theme.appBarTheme.foregroundColor,
    theme.cardTheme.color,
    theme.dialogTheme.backgroundColor,
    theme.bottomSheetTheme.backgroundColor,
    theme.snackBarTheme.backgroundColor,
    theme.snackBarTheme.contentTextStyle?.color,
    theme.tooltipTheme.textStyle?.color,
    theme.navigationBarTheme.backgroundColor,
    theme.navigationBarTheme.indicatorColor,
    theme.navigationRailTheme.backgroundColor,
    theme.navigationRailTheme.indicatorColor,
    theme.navigationDrawerTheme.backgroundColor,
    theme.navigationDrawerTheme.indicatorColor,
    theme.inputDecorationTheme.fillColor,
    theme.chipTheme.backgroundColor,
    theme.chipTheme.selectedColor,
    theme.chipTheme.side?.color,
    theme.dividerTheme.color,
    theme.listTileTheme.iconColor,
    theme.listTileTheme.textColor,
    theme.listTileTheme.selectedColor,
    theme.listTileTheme.selectedTileColor,
    theme.navigationBarTheme.iconTheme?.resolve({})?.color,
    theme.navigationBarTheme.iconTheme?.resolve({WidgetState.selected})?.color,
    theme.navigationBarTheme.labelTextStyle?.resolve({})?.color,
    theme.navigationBarTheme.labelTextStyle?.resolve({
      WidgetState.selected,
    })?.color,
    theme.navigationRailTheme.selectedIconTheme?.color,
    theme.navigationRailTheme.unselectedIconTheme?.color,
    theme.navigationRailTheme.selectedLabelTextStyle?.color,
    theme.navigationRailTheme.unselectedLabelTextStyle?.color,
    theme.navigationDrawerTheme.iconTheme?.resolve({})?.color,
    theme.navigationDrawerTheme.iconTheme?.resolve({
      WidgetState.selected,
    })?.color,
    theme.navigationDrawerTheme.labelTextStyle?.resolve({})?.color,
    theme.navigationDrawerTheme.labelTextStyle?.resolve({
      WidgetState.selected,
    })?.color,
    theme.inputDecorationTheme.labelStyle?.color,
    theme.inputDecorationTheme.hintStyle?.color,
    theme.inputDecorationTheme.enabledBorder?.borderSide.color,
    theme.inputDecorationTheme.focusedBorder?.borderSide.color,
    theme.inputDecorationTheme.errorBorder?.borderSide.color,
    theme.inputDecorationTheme.focusedErrorBorder?.borderSide.color,
    theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
    theme.filledButtonTheme.style?.foregroundColor?.resolve({}),
    theme.outlinedButtonTheme.style?.foregroundColor?.resolve({}),
    theme.outlinedButtonTheme.style?.side?.resolve({})?.color,
    theme.textButtonTheme.style?.foregroundColor?.resolve({}),
    theme.textTheme.bodyMedium?.color,
  };
  return {for (final c in colors) ?c};
}

/// True when [color] equals a palette color, ignoring alpha.
bool isInPalette(Color color, Set<Color> palette) =>
    palette.any((p) => p.toARGB32() & 0xFFFFFF == color.toARGB32() & 0xFFFFFF);
