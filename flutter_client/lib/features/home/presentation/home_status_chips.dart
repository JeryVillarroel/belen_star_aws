import 'package:flutter/material.dart';

import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Four status filter chips for staff mode.
class HomeStatusChips extends StatelessWidget {
  const HomeStatusChips({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label: l10n.homeStatusFilterLabel,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final String s in homeStatusOrder)
            Semantics(
              selected: selected.contains(s),
              child: FilterChip(
                key: Key('home-chip-$s'),
                label: Text(portalStatusLabel(l10n, s)),
                selected: selected.contains(s),
                onSelected: (_) => onToggle(s),
              ),
            ),
        ],
      ),
    );
  }
}
