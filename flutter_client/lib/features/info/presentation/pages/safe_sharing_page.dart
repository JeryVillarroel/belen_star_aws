import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import '../info_page_layout.dart';
import '../info_source_ref.dart';

/// Source keys cited by the safe sharing page (Req 23.3). Language independent.
const List<String> safeSharingPageSourceKeys = [
  'fbi-ic3-psa210514',
  'malwarebytes-missing-person-scams',
  'missing-people-uk-online-safety',
  'essex-police-missing-returns',
];

/// Safe sharing and privacy tips page (Req 8).
class SafeSharingPage extends StatelessWidget {
  const SafeSharingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    Widget bullets(List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('\u2022 ', style: text.bodyLarge),
                Expanded(child: Text(item, style: text.bodyLarge)),
              ],
            ),
          ),
      ],
    );

    Widget paragraph(String body) => Text(body, style: text.bodyLarge);

    return InfoPageLayout(
      title: l10n.infoSafeSharingTitle,
      summary: l10n.infoSafeSharingSummary,
      heroBanner: Text(l10n.infoSafeSharingIntro, style: text.bodyLarge),
      sources: InfoReferenceRegistry.byKeys(safeSharingPageSourceKeys),
      sections: [
        InfoSection(
          title: l10n.infoSafeSharingPublicTitle,
          icon: Icons.visibility_outlined,
          body: bullets([
            l10n.infoSafeSharingPublicItem1,
            l10n.infoSafeSharingPublicItem2,
            l10n.infoSafeSharingPublicItem3,
            l10n.infoSafeSharingPublicItem4,
            l10n.infoSafeSharingPublicItem5,
            l10n.infoSafeSharingPublicItem6,
          ]),
        ),
        InfoSection(
          title: l10n.infoSafeSharingPrivateTitle,
          icon: Icons.lock_outline,
          body: paragraph(l10n.infoSafeSharingPrivateBody),
        ),
        InfoSection(
          title: l10n.infoSafeSharingScamTitle,
          icon: Icons.warning_amber_outlined,
          body: paragraph(l10n.infoSafeSharingScamBody),
        ),
        InfoSection(
          title: l10n.infoSafeSharingTipsTitle,
          icon: Icons.tips_and_updates_outlined,
          body: paragraph(l10n.infoSafeSharingTipsBody),
        ),
        InfoSection(
          title: l10n.infoSafeSharingVerifyTitle,
          icon: Icons.verified_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              paragraph(l10n.infoSafeSharingVerifyBody),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('safe-sharing-link-portal'),
                  onPressed: () =>
                      context.go(const AppRoute.portal().location),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(l10n.infoSafeSharingVerifyTitle),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                ),
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoSafeSharingRemoveTitle,
          icon: Icons.delete_outline,
          body: paragraph(l10n.infoSafeSharingRemoveBody),
        ),
        InfoSection(
          title: l10n.infoSafeSharingAvoidTitle,
          icon: Icons.block_outlined,
          body: bullets([
            l10n.infoSafeSharingAvoidItem1,
            l10n.infoSafeSharingAvoidItem2,
            l10n.infoSafeSharingAvoidItem3,
          ]),
        ),
        InfoSection(
          title: l10n.infoSafeSharingAccountTitle,
          icon: Icons.shield_outlined,
          body: paragraph(l10n.infoSafeSharingAccountBody),
        ),
      ],
    );
  }
}
