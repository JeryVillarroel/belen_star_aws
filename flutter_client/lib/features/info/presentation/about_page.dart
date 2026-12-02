import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/branding/app_logo.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import 'info_page_layout.dart';

/// About page (Req 4): purpose, name origin, roles, limits, channels and links.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    Widget paragraph(String s) => Text(s, style: text.bodyLarge);

    final roles = <(String, String)>[
      (l10n.infoAboutRoleComplainantName, l10n.infoAboutRoleComplainantDesc),
      (l10n.infoAboutRoleReporterName, l10n.infoAboutRoleReporterDesc),
      (l10n.infoAboutRolePoliceName, l10n.infoAboutRolePoliceDesc),
      (l10n.infoAboutRoleAdminName, l10n.infoAboutRoleAdminDesc),
    ];

    Widget link(Key key, String label, AppRoute route) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: key,
        onPressed: () => context.go(route.location),
        icon: const Icon(Icons.arrow_forward),
        label: Text(label),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );

    return InfoPageLayout(
      title: l10n.infoAboutTitle,
      summary: l10n.infoAboutSummary,
      heroBanner: const Center(child: AppLogo(height: 64)),
      sections: [
        InfoSection(
          title: l10n.infoAboutPurposeTitle,
          icon: Icons.flag_outlined,
          body: paragraph(l10n.infoAboutPurposeBody),
        ),
        InfoSection(
          title: l10n.infoAboutNameTitle,
          icon: Icons.star_outline,
          body: paragraph(l10n.infoAboutNameBody),
        ),
        InfoSection(
          title: l10n.infoAboutRolesTitle,
          icon: Icons.groups_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final r in roles)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${r.$1}: ',
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextSpan(text: r.$2),
                      ],
                    ),
                    style: text.bodyLarge,
                  ),
                ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoAboutLimitsTitle,
          icon: Icons.info_outline,
          body: paragraph(l10n.infoAboutLimitsBody),
        ),
        InfoSection(
          title: l10n.infoAboutChannelsTitle,
          icon: Icons.campaign_outlined,
          body: paragraph(l10n.infoAboutChannelsBody),
        ),
        InfoSection(
          title: l10n.infoAboutMoreTitle,
          icon: Icons.menu_book_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              link(
                const Key('about-link-guide'),
                l10n.infoGuideTitle,
                const AppRoute.infoGuide(),
              ),
              link(
                const Key('about-link-how-it-works'),
                l10n.infoHowItWorksTitle,
                const AppRoute.infoHowItWorks(),
              ),
              link(
                const Key('about-link-privacy'),
                l10n.infoPrivacyTitle,
                const AppRoute.infoPrivacy(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
