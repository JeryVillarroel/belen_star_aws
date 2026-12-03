import 'package:flutter/material.dart';

import '../branding/app_logo.dart';
import '../theme/app_tokens.dart';
import '../theme/tokens_fallback.dart';
import 'breakpoints.dart';
import 'nav_surface_scope.dart';

/// One navigation entry. The caller supplies an already localized [label]
/// and filters entries by Profile_Group before building the shell (Req 3.5).
class ShellDestination {
  const ShellDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.showInCompact = true,
    this.indented = false,
    this.tooltip,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  /// False: the entry is hidden in the compact bottom bar.
  final bool showInCompact;

  /// True: the entry is nested under the previous one (rail and side menu).
  final bool indented;

  /// Full title; shown as tooltip and used as semantic label.
  final String? tooltip;
}

/// Navigation shell: bottom bar (compact), rail (medium) or persistent side
/// navigation (expanded). Content is limited to [Breakpoint.maxContentWidth].
///
/// The bar, rail and side menu are wrapped in [NavSurfaceScope] so their
/// colors come from the `nav*` tokens (dark green in the light theme,
/// Req 20.3 to 20.7).
class ResponsiveShell extends StatelessWidget {
  const ResponsiveShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
    this.leading,
    this.trailing,
    this.compactAppBarTitle,
    this.compactSelectedIndex,
    this.groupLabel,
    this.signOut,
  });

  /// Optional sign-out control for signed-in users. Compact: in the app bar.
  /// Medium and expanded: a top row aligned to the end above the content.
  final WidgetBuilder? signOut;

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  /// Slot for the brand mark (rail and side navigation). Defaults to [AppLogo].
  final WidgetBuilder? leading;

  /// Slot for language and theme controls (rail and side navigation).
  final WidgetBuilder? trailing;

  /// Slot for a compact app bar title. Defaults to [AppLogo].
  final WidgetBuilder? compactAppBarTitle;

  /// Selected position inside the compact (filtered) bar. When null it is
  /// derived from [selectedIndex].
  final int? compactSelectedIndex;

  /// Semantic label of the group that starts at the parent of the first
  /// indented entry (side menu only).
  final String? groupLabel;

  /// Builds [b] with a MediaQuery whose width is the shell's own constraint, so
  /// slot builders that read the breakpoint agree with the layout chosen here.
  Widget _scoped(BuildContext context, double width, WidgetBuilder b) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(size: Size(width, mq.size.height)),
      child: Builder(builder: b),
    );
  }

  Widget _leading(BuildContext context, double width) => leading == null
      ? const AppLogo(onNavSurface: true)
      : _scoped(context, width, leading!);

  static const double sideWidth = 280;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bp = Breakpoint.of(constraints.maxWidth);
        final body = Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: Breakpoint.maxContentWidth,
            ),
            child: child,
          ),
        );
        final content = (signOut == null || bp == Breakpoint.compact)
            ? body
            : Column(
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8, top: 4),
                      child: _scoped(context, constraints.maxWidth, signOut!),
                    ),
                  ),
                  Expanded(child: body),
                ],
              );
        final index = destinations.isEmpty
            ? 0
            : selectedIndex.clamp(0, destinations.length - 1);

        // Full-list indexes of the entries shown in the compact bar.
        final compactDests = [
          for (var i = 0; i < destinations.length; i++)
            if (destinations[i].showInCompact) i,
        ];
        var compactIndex = compactSelectedIndex ?? compactDests.indexOf(index);
        compactIndex = compactDests.isEmpty
            ? 0
            : compactIndex.clamp(0, compactDests.length - 1);

        switch (bp) {
          case Breakpoint.compact:
            return Scaffold(
              appBar: AppBar(
                title: compactAppBarTitle?.call(context) ?? const AppLogo(),
                actions: [
                  if (trailing != null)
                    Flexible(
                      child: _scoped(context, constraints.maxWidth, trailing!),
                    ),
                  if (signOut != null)
                    _scoped(context, constraints.maxWidth, signOut!),
                  const SizedBox(width: 8),
                ],
              ),
              body: content,
              bottomNavigationBar: compactDests.length < 2
                  ? null
                  : NavSurfaceScope(
                      child: NavigationBar(
                        selectedIndex: compactIndex,
                        onDestinationSelected: (i) =>
                            onDestinationSelected(compactDests[i]),
                        destinations: [
                          for (final i in compactDests)
                            NavigationDestination(
                              icon: Icon(destinations[i].icon),
                              selectedIcon: Icon(
                                destinations[i].selectedIcon ??
                                    destinations[i].icon,
                              ),
                              label: destinations[i].label,
                            ),
                        ],
                      ),
                    ),
            );
          case Breakpoint.medium:
            return Scaffold(
              body: Row(
                children: [
                  if (destinations.length >= 2)
                    _separated(
                      context,
                      NavSurfaceScope(
                        child: _scrollableRail(
                          constraints.maxHeight,
                          NavigationRail(
                            selectedIndex: index,
                            onDestinationSelected: onDestinationSelected,
                            labelType: NavigationRailLabelType.all,
                            leading: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: leading == null
                                  ? const AppLogo(
                                      showName: false,
                                      height: 48,
                                      onNavSurface: true,
                                    )
                                  : _scoped(
                                      context,
                                      constraints.maxWidth,
                                      leading!,
                                    ),
                            ),
                            destinations: [
                              for (final d in destinations)
                                NavigationRailDestination(
                                  icon: Icon(
                                    d.icon,
                                    size: d.indented ? 20 : 24,
                                  ),
                                  selectedIcon: Icon(
                                    d.selectedIcon ?? d.icon,
                                    size: d.indented ? 20 : 24,
                                  ),
                                  label: _label(d),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(child: content),
                ],
              ),
            );
          case Breakpoint.expanded:
            final groupStart = _groupStart();
            final drawerWidth =
                (sideWidth *
                        MediaQuery.textScalerOf(context)
                            .scale(1)
                            .clamp(1.0, 2.0))
                    .clamp(sideWidth, constraints.maxWidth * 0.5)
                    .toDouble();
            return Scaffold(
              body: Row(
                children: [
                  _separated(
                    context,
                    NavSurfaceScope(
                      child: SizedBox(
                        width: drawerWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              // NavigationDrawer has no `shape` parameter; its
                              // inner Drawer reads it from DrawerTheme. Square
                              // corners keep the panel flush with the edge.
                              child: DrawerTheme(
                                data: DrawerTheme.of(context).copyWith(
                                  shape: const RoundedRectangleBorder(),
                                ),
                                child: NavigationDrawer(
                                  selectedIndex: index,
                                  onDestinationSelected: onDestinationSelected,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        28,
                                        24,
                                        16,
                                        24,
                                      ),
                                      child: _leading(
                                        context,
                                        constraints.maxWidth,
                                      ),
                                    ),
                                    for (
                                      var i = 0;
                                      i < destinations.length;
                                      i++
                                    ) ...[
                                      if (groupLabel != null && i == groupStart)
                                        _groupHeader(context, groupLabel!),
                                      NavigationDrawerDestination(
                                        icon: _drawerIcon(
                                          destinations[i],
                                          false,
                                        ),
                                        selectedIcon: _drawerIcon(
                                          destinations[i],
                                          true,
                                        ),
                                        label: _label(
                                          destinations[i],
                                          maxWidth:
                                              drawerWidth -
                                              24 -
                                              16 -
                                              24 -
                                              12 -
                                              16 -
                                              (destinations[i].indented
                                                  ? 16
                                                  : 0),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            // Pinned below the scrolling destinations so the
                            // language and theme switches stay on screen.
                            if (trailing != null)
                              ColoredBox(
                                color:
                                    Theme.of(context)
                                        .extension<AppTokens>()
                                        ?.navSurface ??
                                    Theme.of(context)
                                        .navigationDrawerTheme
                                        .backgroundColor ??
                                    Theme.of(context).colorScheme.surface,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: constraints.maxHeight * 0.3,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        28,
                                        16,
                                        16,
                                        16,
                                      ),
                                      child: _scoped(
                                        context,
                                        constraints.maxWidth,
                                        trailing!,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: content),
                ],
              ),
            );
        }
      },
    );
  }

  /// Index of the group's first entry (the parent of the first indented one),
  /// or -1 when there is no group.
  int _groupStart() {
    final first = destinations.indexWhere((d) => d.indented);
    return first <= 0 ? -1 : first - 1;
  }

  /// 1 px divider on the content side of the navigation (Req 5.13, 20.4).
  Widget _separated(BuildContext context, Widget nav) {
    final theme = Theme.of(context);
    final border =
        theme.extension<AppTokens>()?.navDivider ?? theme.dividerColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: BorderDirectional(end: BorderSide(color: border, width: 1)),
      ),
      child: nav,
    );
  }

  /// Subtle divider plus small uppercase label that opens the group. Built
  /// inside [NavSurfaceScope], so the divider resolves to `navDivider`. The
  /// label is one point larger than `labelSmall`; its color comes from the
  /// `navGroupLabel` token (white in light, `onSurfaceVariant` in dark).
  Widget _groupHeader(BuildContext context, String label) {
    final theme = Theme.of(context);
    final base = theme.textTheme.labelSmall;
    return Semantics(
      header: true,
      label: label,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
              child: Divider(height: 1),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 16, 8),
              child: Text(
                label.toUpperCase(),
                style: base?.copyWith(
                  fontSize: (base.fontSize ?? 11) + 1,
                  letterSpacing: 0.8,
                  color: appTokensOf(context).navGroupLabel,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerIcon(ShellDestination d, bool selected) {
    final icon = Icon(selected ? (d.selectedIcon ?? d.icon) : d.icon);
    final marked = !selected
        ? icon
        : Builder(
            builder: (context) => Stack(
              clipBehavior: Clip.none,
              alignment: AlignmentDirectional.center,
              children: [
                // 3 px leading indicator; the filled icon is the second cue.
                PositionedDirectional(
                  start: -16,
                  top: 0,
                  bottom: 0,
                  child: SizedBox(
                    width: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color:
                            Theme.of(context)
                                .extension<AppTokens>()
                                ?.navIndicatorBar ??
                            Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                icon,
              ],
            ),
          );
    return d.indented
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            child: marked,
          )
        : marked;
  }

  Widget _label(ShellDestination d, {double? maxWidth}) {
    Widget text = Text(d.label, overflow: TextOverflow.ellipsis, maxLines: 2);
    if (maxWidth != null) {
      text = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: text,
      );
    }
    final tip = d.tooltip;
    if (tip == null) return text;
    return Semantics(
      label: tip,
      child: Tooltip(message: tip, child: text),
    );
  }

  Widget _scrollableRail(double height, Widget rail) {
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: IntrinsicHeight(child: rail),
      ),
    );
  }
}
