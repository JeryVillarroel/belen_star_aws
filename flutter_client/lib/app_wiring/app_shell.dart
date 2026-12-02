import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/domain/nav_entries.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/layout/responsive_shell.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/settings/bloc/settings_cubit.dart';
import 'package:belen_star/features/settings/presentation/language_switch.dart';
import 'package:belen_star/features/settings/presentation/theme_switch.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/app_wiring/info_footer.dart';
import 'package:belen_star/app_wiring/sign_out_button.dart';

/// Navigation destination of the shell: where it goes and how it looks.
class _Dest {
  const _Dest(
    this.path,
    this.icon,
    this.label, {
    this.showInCompact = true,
    this.indented = false,
    this.tooltip,
  });
  final String path;
  final IconData icon;
  final String label;
  final bool showInCompact;
  final bool indented;
  final String? tooltip;
}

IconData _iconFor(NavEntry e) => switch (e) {
  NavEntry.home => Icons.home_outlined,
  NavEntry.cases => Icons.folder_open,
  NavEntry.newCase => Icons.add_circle_outline,
  NavEntry.profile => Icons.person_outline,
  NavEntry.adminUsers => Icons.group_outlined,
  NavEntry.adminStats => Icons.bar_chart,
  NavEntry.adminSync => Icons.sync,
};

String _labelFor(AppLocalizations l10n, NavEntry e, Set<ProfileGroup> groups) =>
    switch (e) {
      NavEntry.home => l10n.authHomeTitle,
      NavEntry.cases =>
        groups.every((g) => g == ProfileGroup.denunciante)
            ? l10n.navMyCases
            : l10n.navAllCases,
      NavEntry.newCase => l10n.navNewCase,
      NavEntry.profile => l10n.navProfile,
      NavEntry.adminUsers => l10n.navUsers,
      NavEntry.adminStats => l10n.navStats,
      NavEntry.adminSync => l10n.navSync,
    };

IconData _infoIcon(RouteKind k) => switch (k) {
  RouteKind.infoAbout => Icons.favorite_border,
  RouteKind.infoGuide => Icons.help_outline,
  RouteKind.infoHowItWorks => Icons.account_tree_outlined,
  RouteKind.infoPrevention => Icons.shield_outlined,
  RouteKind.infoSafeSharing => Icons.share_outlined,
  RouteKind.infoResources => Icons.support_agent_outlined,
  RouteKind.infoFaq => Icons.quiz_outlined,
  RouteKind.infoContact => Icons.mail_outline,
  RouteKind.infoPrivacy => Icons.lock_outline,
  RouteKind.infoTerms => Icons.description_outlined,
  _ => Icons.info_outline,
};

String _infoShortLabel(AppLocalizations l10n, RouteKind k) => switch (k) {
  RouteKind.infoAbout => l10n.infoNavAbout,
  RouteKind.infoGuide => l10n.infoNavGuide,
  RouteKind.infoHowItWorks => l10n.infoNavHowItWorks,
  RouteKind.infoPrevention => l10n.infoNavPrevention,
  RouteKind.infoSafeSharing => l10n.infoNavSafeSharing,
  RouteKind.infoResources => l10n.infoNavResources,
  RouteKind.infoFaq => l10n.infoNavFaq,
  RouteKind.infoContact => l10n.infoNavContact,
  RouteKind.infoPrivacy => l10n.infoNavPrivacy,
  RouteKind.infoTerms => l10n.infoNavTerms,
  _ => l10n.infoNavLabel,
};

/// The Info_Group: the hub followed by the other ten Info_Pages, in the order
/// of [infoRouteKinds], with paths from [routeTemplates].
List<_Dest> _infoGroup(AppLocalizations l10n) => [
  for (final k in infoRouteKinds)
    _Dest(
      routeTemplates[k]!,
      _infoIcon(k),
      _infoShortLabel(l10n, k),
      showInCompact: k == RouteKind.infoHub,
      indented: k != RouteKind.infoHub,
      tooltip: infoPageTitle(l10n, k),
    ),
];

/// Destinations for the current user: the entries of the user's Profile_Groups
/// (Req 3.5) or Portal and Sign in for an anonymous visitor, followed by the
/// Info_Group.
List<_Dest> _destinationsFor(AppLocalizations l10n, AuthState auth) {
  if (auth is Authenticated) {
    return [
      for (final e in navEntriesFor(auth.groups))
        _Dest(e.path, _iconFor(e), _labelFor(l10n, e, auth.groups)),
      ..._infoGroup(l10n),
    ];
  }
  return [
    _Dest('/', Icons.public, l10n.navPortal),
    _Dest('/login', Icons.login, l10n.navSignIn),
    ..._infoGroup(l10n),
  ];
}

/// Index of the destination that owns [path] (longest prefix wins).
int selectedIndexFor(List<String> paths, String path) {
  var best = -1;
  var bestLen = -1;
  for (var i = 0; i < paths.length; i++) {
    final p = paths[i];
    final matches = p == '/'
        ? path == '/'
        : (path == p || path.startsWith('$p/'));
    if (matches && p.length > bestLen) {
      best = i;
      bestLen = p.length;
    }
  }
  return best < 0 ? 0 : best;
}

/// Index of the selected destination: the entry of the Info_Page on an info
/// route (decided by [AppRoute.kind], so a trailing slash does not matter),
/// otherwise the longest-prefix match.
@visibleForTesting
int selectedIndexForRoute(List<String> paths, AppRoute route, String path) {
  if (infoRouteKinds.contains(route.kind)) {
    final i = paths.indexOf(routeTemplates[route.kind]!);
    if (i >= 0) return i;
  }
  return selectedIndexFor(paths, path);
}

/// Position of the selected destination within the Bottom_Bar subset. On any
/// Info_Page this is the "Información" entry.
int _compactSelectedIndex(List<_Dest> dests, AppRoute route, String path) {
  final compact = dests.where((d) => d.showInCompact).toList();
  final selected = infoRouteKinds.contains(route.kind)
      ? routeTemplates[RouteKind.infoHub]
      : dests[selectedIndexForRoute(
              [for (final d in dests) d.path],
              route,
              path,
            )]
            .path;
  final i = compact.indexWhere((d) => d.path == selected);
  return i < 0 ? 0 : i;
}

/// Wraps every screen in the [ResponsiveShell] with the navigation of the
/// signed-in user and the language switch (Req 3.5, 16.3).
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.route, required this.child});

  final AppRoute route;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, auth) {
        final dests = _destinationsFor(l10n, auth);
        final path = Uri.parse(route.location).path;
        return ResponsiveShell(
          destinations: [
            for (final d in dests)
              ShellDestination(
                icon: d.icon,
                label: d.label,
                showInCompact: d.showInCompact,
                indented: d.indented,
                tooltip: d.tooltip,
              ),
          ],
          selectedIndex: selectedIndexForRoute(
            [for (final d in dests) d.path],
            route,
            path,
          ),
          compactSelectedIndex: _compactSelectedIndex(dests, route, path),
          groupLabel: l10n.infoNavLabel,
          signOut: auth is Authenticated
              ? (context) => SignOutButton(
                  foregroundColor:
                      Breakpoint.of(MediaQuery.sizeOf(context).width) ==
                          Breakpoint.compact
                      ? Theme.of(context).appBarTheme.foregroundColor
                      : Theme.of(context).colorScheme.onSurface,
                  iconOnly: MediaQuery.sizeOf(context).width < 400,
                )
              : null,
          onDestinationSelected: (i) => context.go(dests[i].path),
          leading: (context) =>
              Breakpoint.of(MediaQuery.sizeOf(context).width) ==
                  Breakpoint.medium
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppLogo(showName: false, height: 48, onNavSurface: true),
                    SizedBox(height: 8),
                    _LanguageMenu(),
                    ThemeMenu(),
                  ],
                )
              : const AppLogo(onNavSurface: true),
          trailing: (context) =>
              Breakpoint.of(MediaQuery.sizeOf(context).width) ==
                  Breakpoint.expanded
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LanguageSwitch(),
                    SizedBox(height: 12),
                    ThemeSwitch(),
                  ],
                )
              : const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LanguageSwitch(),
                      SizedBox(width: 8),
                      ThemeSwitch(),
                    ],
                  ),
                ),
          child: LayoutBuilder(
            builder: (context, box) => Column(
              children: [
                Expanded(child: child),
                // Bounded slot: the footer scrolls internally and the page
                // content keeps at least 75% of the height.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: box.hasBoundedHeight
                        ? box.maxHeight * 0.25
                        : double.infinity,
                  ),
                  child: const InfoFooter(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Compact language selector for the navigation rail.
class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      key: const Key('language-menu'),
      tooltip: l10n.language,
      icon: const Icon(Icons.language),
      onSelected: (code) =>
          context.read<SettingsCubit>().localeChanged(Locale(code)),
      itemBuilder: (_) => [
        PopupMenuItem(value: 'es', child: Text(l10n.languageSpanish)),
        PopupMenuItem(value: 'en', child: Text(l10n.languageEnglish)),
      ],
    );
  }
}
