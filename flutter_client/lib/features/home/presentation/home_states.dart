import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/widgets/empty_state_view.dart';
import 'package:belen_star/core/widgets/error_state_view.dart';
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
    return EmptyStateView(key: const Key('home-empty'), title: message);
  }
}

/// Error message with a retry button.
class HomeErrorView extends StatelessWidget {
  const HomeErrorView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return ErrorStateView(
      key: const Key('home-error'),
      message: l10n.homeLoadFailed,
      retryKey: const Key('home-retry'),
      retryLabel: l10n.homeRetry,
      onRetry: onRetry,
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
