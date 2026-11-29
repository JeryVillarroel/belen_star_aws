import 'package:flutter/material.dart';

import '../branding/app_logo.dart';
import 'breakpoints.dart';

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

  Widget _leading(BuildContext context) =>
      leading?.call(context) ?? const AppLogo();

  static const double sideWidth = 280;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final bp = Breakpoint.of(constraints.maxWidth);
      final body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: Breakpoint.maxContentWidth),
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
                    child: signOut!(context),
                  ),
                ),
                Expanded(child: body),
              ],
            );
      final index =
          destinations.isEmpty ? 0 : selectedIndex.clamp(0, destinations.length - 1);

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
                if (trailing != null) Flexible(child: trailing!(context)),
                if (signOut != null) signOut!(context),
              ],
            ),
            body: content,
            bottomNavigationBar: compactDests.length < 2
                ? null
                : NavigationBar(
                    selectedIndex: compactIndex,
                    onDestinationSelected: (i) =>
                        onDestinationSelected(compactDests[i]),
                    destinations: [
                      for (final i in compactDests)
                        NavigationDestination(
                          icon: Icon(destinations[i].icon),
                          selectedIcon: Icon(destinations[i].selectedIcon ??
                              destinations[i].icon),
                          label: destinations[i].label,
                        ),
                    ],
                  ),
          );
        case Breakpoint.medium:
          return Scaffold(
            body: Row(
              children: [
                if (destinations.length >= 2)
                  _scrollableRail(
                    constraints.maxHeight,
                    NavigationRail(
                      selectedIndex: index,
                      onDestinationSelected: onDestinationSelected,
                      labelType: NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: leading?.call(context) ??
                            const AppLogo(showName: false, height: 48),
                      ),
                      destinations: [
                        for (final d in destinations)
                          NavigationRailDestination(
                            icon: Icon(d.icon, size: d.indented ? 20 : 24),
                            selectedIcon: Icon(d.selectedIcon ?? d.icon,
                                size: d.indented ? 20 : 24),
                            label: _label(d),
                          ),
                      ],
                    ),
                  ),
                Expanded(child: content),
              ],
            ),
          );
        case Breakpoint.expanded:
          final groupStart = _groupStart();
          final drawerWidth = (sideWidth *
                  MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0))
              .clamp(sideWidth, constraints.maxWidth * 0.5)
              .toDouble();
          return Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: drawerWidth,
                  child: NavigationDrawer(
                    selectedIndex: index,
                    onDestinationSelected: onDestinationSelected,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 16, 16, 16),
                        child: _leading(context),
                      ),
                      for (var i = 0; i < destinations.length; i++) ...[
                        if (groupLabel != null && i == groupStart)
                          Semantics(
                            header: true,
                            label: groupLabel,
                            child: const SizedBox.shrink(),
                          ),
                        NavigationDrawerDestination(
                          icon: _drawerIcon(destinations[i], false),
                          selectedIcon: _drawerIcon(destinations[i], true),
                          label: _label(destinations[i],
                              maxWidth: drawerWidth -
                                  24 -
                                  16 -
                                  24 -
                                  12 -
                                  16 -
                                  (destinations[i].indented ? 16 : 0)),
                        ),
                      ],
                      if (trailing != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 16, 16, 16),
                          child: trailing!(context),
                        ),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          );
      }
    });
  }

  /// Index of the group's first entry (the parent of the first indented one),
  /// or -1 when there is no group.
  int _groupStart() {
    final first = destinations.indexWhere((d) => d.indented);
    return first <= 0 ? -1 : first - 1;
  }

  Widget _drawerIcon(ShellDestination d, bool selected) {
    final icon = Icon(selected ? (d.selectedIcon ?? d.icon) : d.icon);
    return d.indented
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            child: icon,
          )
        : icon;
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
    return Semantics(label: tip, child: Tooltip(message: tip, child: text));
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
