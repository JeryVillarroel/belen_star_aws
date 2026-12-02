import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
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
///
/// Centered, capped at [Breakpoint.maxContentWidth], with a 1 px top border.
/// Content scrolls instead of overflowing (for example at 200% text scale).
class InfoFooter extends StatelessWidget {
  const InfoFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final tokens = theme.extension<AppTokens>()!;
    final compact =
        Breakpoint.of(MediaQuery.sizeOf(context).width) == Breakpoint.compact;
    final linkStyle = TextButton.styleFrom(
      foregroundColor: tokens.body.color,
      textStyle: tokens.label,
      minimumSize: Size(0, compact ? 48 : 40),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space12),
    ).copyWith(
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused) ||
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed)) {
          return tokens.hoverOverlay;
        }
        return null;
      }),
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused)
              ? BorderSide(color: tokens.focusRing, width: 2)
              : null),
    );
    return Semantics(
      container: true,
      label: l10n.infoFooterLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: tokens.hairlineBorder)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space16,
            vertical: AppTokens.space8,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: Breakpoint.maxContentWidth),
              child: Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppTokens.space4,
                runSpacing: AppTokens.space4,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space8,
                    ),
                    child: Text(
                      l10n.infoFooterHeading.toUpperCase(),
                      style: tokens.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  for (final k in infoRouteKinds)
                    TextButton(
                      key: Key('info-footer-${k.name}'),
                      style: linkStyle,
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
