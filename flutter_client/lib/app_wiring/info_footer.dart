import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// The eleven Info_Page kinds, in the order the footer lists them.
const List<RouteKind> infoRouteKinds = [
  RouteKind.infoHub,
  RouteKind.infoAbout,
  RouteKind.infoGuide,
  RouteKind.infoHowItWorks,
  RouteKind.infoPrevention,
  RouteKind.infoSafeSharing,
  RouteKind.infoResources,
  RouteKind.infoFaq,
  RouteKind.infoContact,
  RouteKind.infoPrivacy,
  RouteKind.infoTerms,
];

/// Full localized title of an Info_Page kind (empty for non-info kinds).
String infoPageTitle(AppLocalizations l10n, RouteKind k) => switch (k) {
      RouteKind.infoHub => l10n.infoHubTitle,
      RouteKind.infoAbout => l10n.infoAboutTitle,
      RouteKind.infoGuide => l10n.infoGuideTitle,
      RouteKind.infoHowItWorks => l10n.infoHowItWorksTitle,
      RouteKind.infoPrevention => l10n.infoPreventionTitle,
      RouteKind.infoSafeSharing => l10n.infoSafeSharingTitle,
      RouteKind.infoResources => l10n.infoResourcesTitle,
      RouteKind.infoFaq => l10n.infoFaqTitle,
      RouteKind.infoContact => l10n.infoContactTitle,
      RouteKind.infoPrivacy => l10n.infoPrivacyTitle,
      RouteKind.infoTerms => l10n.infoTermsTitle,
      _ => '',
    };

/// Links to every Info_Page, shown under the content of the shell (Req 2).
class InfoFooter extends StatelessWidget {
  const InfoFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label: l10n.infoFooterLabel,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 112),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 4,
                runSpacing: 0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.infoFooterHeading,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  for (final k in infoRouteKinds)
                    TextButton(
                      key: Key('info-footer-${k.name}'),
                      onPressed: () => context.go(routeTemplates[k]!),
                      child: Text(infoPageTitle(l10n, k)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
