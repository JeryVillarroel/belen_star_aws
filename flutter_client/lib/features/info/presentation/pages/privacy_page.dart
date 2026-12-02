import 'package:flutter/material.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import '../info_page_layout.dart';
import '../info_source_ref.dart';
import 'legal_page_parts.dart';

/// Source keys cited by the privacy page (Req 23.3). The policy states the
/// platform's own practices, so no external sources are cited.
const List<String> privacyPageSourceKeys = <String>[];

/// Privacy policy page (Req 12).
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    Widget paragraph(String s) => Text(s, style: text.bodyLarge);

    return InfoPageLayout(
      title: l10n.infoPrivacyTitle,
      summary: l10n.infoPrivacySummary,
      heroBanner: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.infoPrivacyIntro, style: text.bodyLarge),
          const SizedBox(height: 12),
          const LegalMeta(),
        ],
      ),
      sources: InfoReferenceRegistry.byKeys(privacyPageSourceKeys),
      sections: [
        InfoSection(
          title: l10n.infoPrivacyDataTitle,
          icon: Icons.storage_outlined,
          body: LegalBullets(
            items: [
              l10n.infoPrivacyDataItem1,
              l10n.infoPrivacyDataItem2,
              l10n.infoPrivacyDataItem3,
              l10n.infoPrivacyDataItem4,
              l10n.infoPrivacyDataItem5,
              l10n.infoPrivacyDataItem6,
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoPrivacyPurposeTitle,
          icon: Icons.track_changes_outlined,
          body: paragraph(l10n.infoPrivacyPurposeBody),
        ),
        InfoSection(
          title: l10n.infoPrivacyRecipientsTitle,
          icon: Icons.share_outlined,
          body: LegalBullets(
            items: [
              l10n.infoPrivacyRecipientAws,
              l10n.infoPrivacyRecipientKapso,
              l10n.infoPrivacyRecipientFacebook,
              l10n.infoPrivacyRecipientTiktok,
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoPrivacyPublicTitle,
          icon: Icons.public,
          body: paragraph(l10n.infoPrivacyPublicBody),
        ),
        InfoSection(
          title: l10n.infoPrivacyRestrictedTitle,
          icon: Icons.lock_outline,
          body: paragraph(l10n.infoPrivacyRestrictedBody),
        ),
        InfoSection(
          title: l10n.infoPrivacyFaceTitle,
          icon: Icons.face_outlined,
          body: paragraph(l10n.infoPrivacyFaceBody),
        ),
        InfoSection(
          title: l10n.infoPrivacyRightsTitle,
          icon: Icons.verified_user_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              paragraph(l10n.infoPrivacyRightsBody),
              LegalLink(
                label: l10n.infoPrivacyContactLink,
                route: const AppRoute.infoContact(),
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoPrivacyStorageTitle,
          icon: Icons.cookie_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              paragraph(l10n.infoPrivacyStorageBody),
              const SizedBox(height: 8),
              LegalBullets(
                items: [
                  l10n.infoPrivacyStorageItem1,
                  l10n.infoPrivacyStorageItem2,
                  l10n.infoPrivacyStorageItem3,
                  l10n.infoPrivacyStorageItem4,
                ],
              ),
              const SizedBox(height: 8),
              paragraph(l10n.infoPrivacyCookieFree),
            ],
          ),
        ),
      ],
    );
  }
}
