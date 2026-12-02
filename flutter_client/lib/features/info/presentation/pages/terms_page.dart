import 'package:flutter/material.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import '../info_page_layout.dart';
import '../info_source_ref.dart';
import 'legal_page_parts.dart';

/// Source keys cited by the terms page (Req 23.3). The terms state the
/// platform's own rules, so no external sources are cited.
const List<String> termsPageSourceKeys = <String>[];

/// Terms of use page (Req 13).
class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    Widget paragraph(String s) => Text(s, style: text.bodyLarge);

    return InfoPageLayout(
      title: l10n.infoTermsTitle,
      summary: l10n.infoTermsSummary,
      heroBanner: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.infoTermsIntro, style: text.bodyLarge),
          const SizedBox(height: 12),
          const LegalMeta(),
        ],
      ),
      sources: InfoReferenceRegistry.byKeys(termsPageSourceKeys),
      sections: [
        InfoSection(
          title: l10n.infoTermsServiceTitle,
          icon: Icons.info_outline,
          body: paragraph(l10n.infoTermsServiceBody),
        ),
        InfoSection(
          title: l10n.infoTermsTruthTitle,
          icon: Icons.fact_check_outlined,
          body: paragraph(l10n.infoTermsTruthBody),
        ),
        InfoSection(
          title: l10n.infoTermsProhibitedTitle,
          icon: Icons.block,
          body: LegalBullets(
            items: [
              l10n.infoTermsProhibitedItem1,
              l10n.infoTermsProhibitedItem2,
              l10n.infoTermsProhibitedItem3,
              l10n.infoTermsProhibitedItem4,
              l10n.infoTermsProhibitedItem5,
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoTermsResponsibilityTitle,
          icon: Icons.person_outline,
          body: paragraph(l10n.infoTermsResponsibilityBody),
        ),
        InfoSection(
          title: l10n.infoTermsCaseStatusTitle,
          icon: Icons.assignment_outlined,
          body: paragraph(l10n.infoTermsCaseStatusBody),
        ),
        InfoSection(
          title: l10n.infoTermsPrivacyTitle,
          icon: Icons.privacy_tip_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              paragraph(l10n.infoTermsPrivacyBody),
              LegalLink(
                label: l10n.infoTermsPrivacyLink,
                route: const AppRoute.infoPrivacy(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
