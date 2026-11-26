import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Effective date, version and (while the draft flag is 'true') the legal
/// review notice shared by the privacy and terms pages.
class LegalMeta extends StatelessWidget {
  const LegalMeta({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final isDraft = l10n.infoLegalIsDraft.trim().toLowerCase() == 'true';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.infoLegalEffectiveDate(l10n.infoLegalEffectiveDateValue),
          style: text.bodyMedium,
        ),
        Text(
          l10n.infoLegalVersion(l10n.infoLegalVersionValue),
          style: text.bodyMedium,
        ),
        if (isDraft) ...[
          const SizedBox(height: 12),
          Card(
            key: const Key('legal-draft-notice'),
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.gavel_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.infoLegalDraftNotice,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(l10n.infoLegalDraftOrigin, style: text.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Bulleted list of already-localized strings.
class LegalBullets extends StatelessWidget {
  const LegalBullets({super.key, required this.items});
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('\u2022  ', style: style),
                Expanded(child: Text(s, style: style)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Left-aligned link button to an internal route.
class LegalLink extends StatelessWidget {
  const LegalLink({
    super.key,
    required this.label,
    required this.route,
  });
  final String label;
  final AppRoute route;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => context.go(route.location),
      icon: const Icon(Icons.arrow_forward),
      label: Text(label),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
  );
}
