import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import '../info_page_layout.dart';

/// Hub width: wider than text pages so the cards form a grid.
const double _hubMaxWidth = 960;

class _HubEntry {
  const _HubEntry(this.route, this.icon, this.title, this.summary);

  final AppRoute route;
  final IconData icon;
  final String title;
  final String summary;
}

/// Hub listing every info page. The guide card comes first and is marked as
/// the emergency entry (Req 3).
class InfoHubPage extends StatelessWidget {
  const InfoHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final guide = _HubEntry(
      const AppRoute.infoGuide(),
      Icons.sos_outlined,
      l10n.infoGuideTitle,
      l10n.infoGuideSummary,
    );
    final others = <_HubEntry>[
      _HubEntry(
        const AppRoute.infoAbout(),
        Icons.info_outline,
        l10n.infoAboutTitle,
        l10n.infoAboutSummary,
      ),
      _HubEntry(
        const AppRoute.infoHowItWorks(),
        Icons.route_outlined,
        l10n.infoHowItWorksTitle,
        l10n.infoHowItWorksSummary,
      ),
      _HubEntry(
        const AppRoute.infoPrevention(),
        Icons.shield_outlined,
        l10n.infoPreventionTitle,
        l10n.infoPreventionSummary,
      ),
      _HubEntry(
        const AppRoute.infoSafeSharing(),
        Icons.share_outlined,
        l10n.infoSafeSharingTitle,
        l10n.infoSafeSharingSummary,
      ),
      _HubEntry(
        const AppRoute.infoResources(),
        Icons.phone_in_talk_outlined,
        l10n.infoResourcesTitle,
        l10n.infoResourcesSummary,
      ),
      _HubEntry(
        const AppRoute.infoFaq(),
        Icons.help_outline,
        l10n.infoFaqTitle,
        l10n.infoFaqSummary,
      ),
      _HubEntry(
        const AppRoute.infoContact(),
        Icons.mail_outline,
        l10n.infoContactTitle,
        l10n.infoContactSummary,
      ),
      _HubEntry(
        const AppRoute.infoPrivacy(),
        Icons.lock_outline,
        l10n.infoPrivacyTitle,
        l10n.infoPrivacySummary,
      ),
      _HubEntry(
        const AppRoute.infoTerms(),
        Icons.gavel_outlined,
        l10n.infoTermsTitle,
        l10n.infoTermsSummary,
      ),
    ];

    return InfoPageLayout(
      title: l10n.infoHubTitle,
      summary: l10n.infoHubSummary,
      maxWidth: _hubMaxWidth,
      sections: const <InfoSection>[],
      heroBanner: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.infoHubIntro),
          const SizedBox(height: 16),
          _EmergencyBanner(
            message: l10n.infoHubEmergencyBanner,
            linkLabel: l10n.infoHubEmergencyLink,
            onLink: () => context.go(const AppRoute.infoResources().location),
          ),
          const SizedBox(height: 16),
          _HubCard(
            key: const Key('info-hub-card-guide'),
            entry: guide,
            emergencyTag: l10n.infoHubEmergencyTag,
            hint: l10n.infoHubCardHint(guide.title),
          ),
          const SizedBox(height: AppTokens.space12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 2 : 1;
              const gap = AppTokens.space12;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final e in others)
                    SizedBox(
                      width: width,
                      child: _HubCard(
                        entry: e,
                        hint: l10n.infoHubCardHint(e.title),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EmergencyBanner extends StatelessWidget {
  const _EmergencyBanner({
    required this.message,
    required this.linkLabel,
    required this.onLink,
  });

  final String message;
  final String linkLabel;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: const Key('info-hub-emergency-banner'),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: AppTokens.radius12,
        border: Border.all(color: scheme.error),
      ),
      child: Padding(
        padding: AppTokens.padding16,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('info-hub-emergency-link'),
                onPressed: onLink,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: scheme.onErrorContainer,
                ),
                child: Text(linkLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({
    super.key,
    required this.entry,
    required this.hint,
    this.emergencyTag,
  });

  final _HubEntry entry;
  final String hint;
  final String? emergencyTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final emergency = emergencyTag != null;
    return Semantics(
      button: true,
      hint: hint,
      child: BorderedCard(
        borderColor: emergency ? scheme.error : null,
        onTap: () => context.go(entry.route.location),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  entry.icon,
                  color: emergency ? scheme.error : scheme.primary,
                ),
              ),
              const SizedBox(width: AppTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (emergency) ...[
                      Chip(
                        key: const Key('info-hub-emergency-tag'),
                        label: Text(emergencyTag!),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(height: AppTokens.space4),
                    ],
                    Text(entry.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppTokens.space4),
                    Text(entry.summary),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.space8),
              const ExcludeSemantics(child: Icon(Icons.chevron_right)),
            ],
          ),
        ),
      ),
    );
  }
}
