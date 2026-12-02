import 'package:flutter/material.dart';

import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Segmented button that selects the Home scope (default view or all cases).
class HomeScopeSwitch extends StatelessWidget {
  const HomeScopeSwitch({
    super.key,
    required this.scope,
    required this.onChanged,
  });

  final HomeScope scope;
  final ValueChanged<HomeScope> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label: l10n.homeScopeLabel,
      child: SegmentedButton<HomeScope>(
        key: const Key('home-scope-switch'),
        showSelectedIcon: true,
        segments: <ButtonSegment<HomeScope>>[
          ButtonSegment<HomeScope>(
            value: HomeScope.defaultView,
            label: Text(
              l10n.homeScopeDefault,
              key: const Key('home-scope-default'),
            ),
          ),
          ButtonSegment<HomeScope>(
            value: HomeScope.allCases,
            label: Text(l10n.homeScopeAll, key: const Key('home-scope-all')),
          ),
        ],
        selected: <HomeScope>{scope},
        onSelectionChanged: (Set<HomeScope> s) {
          if (s.isNotEmpty) onChanged(s.first);
        },
      ),
    );
  }
}
