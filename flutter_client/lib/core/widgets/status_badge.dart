import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../models/case_models.dart' show CaseStatus;
import '../theme/app_tokens.dart';

/// Pill showing a [CaseStatus] as an icon plus text, so the status is never
/// conveyed by color alone. Colors come from [AppTokens.status].
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final CaseStatus status;

  /// Icon paired with each status.
  static IconData iconFor(CaseStatus status) => switch (status) {
    CaseStatus.activo => Icons.notifications_active_outlined,
    CaseStatus.enInvestigacion => Icons.search,
    CaseStatus.encontrado => Icons.check_circle_outline,
    CaseStatus.cerrado => Icons.lock_outline,
  };

  /// Localized label of each status.
  static String labelFor(AppLocalizations l10n, CaseStatus status) =>
      switch (status) {
        CaseStatus.activo => l10n.casesStatusActivo,
        CaseStatus.enInvestigacion => l10n.casesStatusEnInvestigacion,
        CaseStatus.encontrado => l10n.casesStatusEncontrado,
        CaseStatus.cerrado => l10n.casesStatusCerrado,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final style = tokens.status.of(status);
    final label = labelFor(AppLocalizations.of(context)!, status);

    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: style.background,
          borderRadius: AppTokens.radius8,
          border: Border.all(color: style.border),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppTokens.space8,
            vertical: AppTokens.space4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(iconFor(status), size: 16, color: style.foreground),
              const SizedBox(width: AppTokens.space4),
              Flexible(
                child: Text(
                  label,
                  style: tokens.label.copyWith(color: style.foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
