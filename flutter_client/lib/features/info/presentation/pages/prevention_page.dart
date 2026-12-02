import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import '../info_page_layout.dart';
import '../info_source_ref.dart';

/// Source keys cited by the prevention page (Req 23.3). Language independent.
const List<String> preventionPageSourceKeys = [
  'ncmec-is-your-child-missing',
  'icmec-imcd',
  'missing-people-uk-online-safety',
];

/// Prevention and safety page (Req 7): five lists and a link to Resources.
class PreventionPage extends StatelessWidget {
  const PreventionPage({super.key});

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

    return InfoPageLayout(
      title: l10n.infoPreventionTitle,
      summary: l10n.infoPreventionSummary,
      heroBanner: Text(l10n.infoPreventionIntro, style: text.bodyLarge),
      sources: InfoReferenceRegistry.byKeys(preventionPageSourceKeys),
      sections: [
        InfoSection(
          title: l10n.infoPreventionPreparednessTitle,
          icon: Icons.checklist_outlined,
          body: bullets([
            l10n.infoPreventionPreparednessItem1,
            l10n.infoPreventionPreparednessItem2,
            l10n.infoPreventionPreparednessItem3,
            l10n.infoPreventionPreparednessItem4,
          ]),
        ),
        InfoSection(
          title: l10n.infoPreventionChildrenTitle,
          icon: Icons.child_care_outlined,
          body: bullets([
            l10n.infoPreventionChildrenItem1,
            l10n.infoPreventionChildrenItem2,
            l10n.infoPreventionChildrenItem3,
          ]),
        ),
        InfoSection(
          title: l10n.infoPreventionOlderTitle,
          icon: Icons.elderly_outlined,
          body: bullets([
            l10n.infoPreventionOlderItem1,
            l10n.infoPreventionOlderItem2,
          ]),
        ),
        InfoSection(
          title: l10n.infoPreventionTravelTitle,
          icon: Icons.luggage_outlined,
          body: bullets([
            l10n.infoPreventionTravelItem1,
            l10n.infoPreventionTravelItem2,
          ]),
        ),
        InfoSection(
          title: l10n.infoPreventionWarningTitle,
          icon: Icons.warning_amber_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l10n.infoPreventionWarningIntro,
                  style: text.bodyLarge,
                ),
              ),
              bullets([
                l10n.infoPreventionWarningItem1,
                l10n.infoPreventionWarningItem2,
                l10n.infoPreventionWarningItem3,
              ]),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('prevention-link-resources'),
                  onPressed: () =>
                      context.go(const AppRoute.infoResources().location),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(l10n.infoPreventionResourcesLink),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
