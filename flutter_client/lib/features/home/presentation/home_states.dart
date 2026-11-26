import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Message shown when the load succeeds with no cases.
class HomeEmptyView extends StatelessWidget {
  const HomeEmptyView({super.key, required this.mode, required this.scope});

  final HomeMode mode;
  final HomeScope scope;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final String message = scope == HomeScope.allCases
        ? l10n.homeEmptyAll
        : switch (mode) {
            HomeMode.staff => l10n.homeEmptyStaff,
            HomeMode.reporter => l10n.homeEmptyReporter,
            HomeMode.complainant || HomeMode.none => l10n.homeEmptyComplainant,
          };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(message, key: const Key('home-empty'), textAlign: TextAlign.center),
      ),
    );
  }
}

/// Error message with a retry button.
class HomeErrorView extends StatelessWidget {
  const HomeErrorView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(l10n.homeLoadFailed, key: const Key('home-error'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('home-retry'),
            onPressed: onRetry,
            child: Text(l10n.homeRetry),
          ),
        ],
      ),
    );
  }
}

/// Link from the Home to the information guide.
class HomeGuideLink extends StatelessWidget {
  const HomeGuideLink({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return TextButton.icon(
      key: const Key('home-guide-link'),
      onPressed: () => context.go(const AppRoute.infoGuide().location),
      icon: const Icon(Icons.menu_book_outlined),
      label: Text(l10n.homeGuideLink),
    );
  }
}
