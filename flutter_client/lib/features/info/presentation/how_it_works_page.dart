import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'info_page_layout.dart';

enum _Cell { yes, no, own, all }

/// Rows of the role-by-action table. Column order: Complainant, Reporter,
/// Police, Admin. Derived from `capabilities.dart` and the role rules.
const List<List<_Cell>> _matrix = [
  [_Cell.yes, _Cell.no, _Cell.no, _Cell.no], // 1 register a case
  [_Cell.own, _Cell.no, _Cell.no, _Cell.no], // 2 edit and publish
  [_Cell.own, _Cell.no, _Cell.all, _Cell.all], // 3 change status
  [_Cell.own, _Cell.no, _Cell.all, _Cell.all], // 4 list of cases
  [_Cell.yes, _Cell.yes, _Cell.yes, _Cell.yes], // 5 report a sighting
  [_Cell.own, _Cell.no, _Cell.all, _Cell.all], // 6 review sightings and map
  [_Cell.no, _Cell.no, _Cell.no, _Cell.yes], // 7 administer users
];

/// "How it works" page (Req 6).
class HowItWorksPage extends StatelessWidget {
  const HowItWorksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    final stages = <(String, String)>[
      (l10n.infoHowItWorksStage1Title, l10n.infoHowItWorksStage1Body),
      (l10n.infoHowItWorksStage2Title, l10n.infoHowItWorksStage2Body),
      (l10n.infoHowItWorksStage3Title, l10n.infoHowItWorksStage3Body),
      (l10n.infoHowItWorksStage4Title, l10n.infoHowItWorksStage4Body),
      (l10n.infoHowItWorksStage5Title, l10n.infoHowItWorksStage5Body),
      (l10n.infoHowItWorksStage6Title, l10n.infoHowItWorksStage6Body),
      (l10n.infoHowItWorksStage7Title, l10n.infoHowItWorksStage7Body),
    ];
    final statuses = <(String, String)>[
      (l10n.infoHowItWorksStatusActivoName, l10n.infoHowItWorksStatusActivoDesc),
      (
        l10n.infoHowItWorksStatusEnInvestigacionName,
        l10n.infoHowItWorksStatusEnInvestigacionDesc,
      ),
      (
        l10n.infoHowItWorksStatusEncontradoName,
        l10n.infoHowItWorksStatusEncontradoDesc,
      ),
      (l10n.infoHowItWorksStatusCerradoName, l10n.infoHowItWorksStatusCerradoDesc),
    ];
    final actions = <String>[
      l10n.infoHowItWorksAction1,
      l10n.infoHowItWorksAction2,
      l10n.infoHowItWorksAction3,
      l10n.infoHowItWorksAction4,
      l10n.infoHowItWorksAction5,
      l10n.infoHowItWorksAction6,
      l10n.infoHowItWorksAction7,
    ];
    final headers = <String>[
      l10n.infoHowItWorksTableComplainantHeader,
      l10n.infoHowItWorksTableReporterHeader,
      l10n.infoHowItWorksTablePoliceHeader,
      l10n.infoHowItWorksTableAdminHeader,
    ];

    String cellText(_Cell c) => switch (c) {
          _Cell.yes => l10n.infoHowItWorksCellYes,
          _Cell.no => l10n.infoHowItWorksCellNo,
          _Cell.own => l10n.infoHowItWorksCellOwn,
          _Cell.all => l10n.infoHowItWorksCellAll,
        };

    Widget titledList(List<(String, String)> items, {bool numbered = false}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  container: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        numbered
                            ? '${i + 1}. ${items[i].$1}'
                            : items[i].$1,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(items[i].$2, style: text.bodyLarge),
                    ],
                  ),
                ),
              ),
          ],
        );

    final table = Semantics(
      container: true,
      label: l10n.infoHowItWorksTableCaption,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.infoHowItWorksTableCaption, style: text.bodyMedium),
          const SizedBox(height: 8),
          // Horizontal scroll keeps the table readable at 320 px.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 20,
              dataRowMinHeight: 56,
              dataRowMaxHeight: 96,
              columns: [
                DataColumn(
                  label: SizedBox(
                    width: 200,
                    child: Text(l10n.infoHowItWorksTableActionHeader),
                  ),
                ),
                for (final h in headers) DataColumn(label: Text(h)),
              ],
              rows: [
                for (var r = 0; r < actions.length; r++)
                  DataRow(
                    cells: [
                      DataCell(
                        SizedBox(width: 200, child: Text(actions[r])),
                      ),
                      for (final c in _matrix[r]) DataCell(Text(cellText(c))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return InfoPageLayout(
      title: l10n.infoHowItWorksTitle,
      summary: l10n.infoHowItWorksSummary,
      sections: [
        InfoSection(
          title: l10n.infoHowItWorksStagesTitle,
          icon: Icons.timeline,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoHowItWorksIntro, style: text.bodyLarge),
              const SizedBox(height: 12),
              titledList(stages, numbered: true),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: const Key('how-register-link'),
                    onPressed: () =>
                        context.go(const AppRoute.register().location),
                    child: Text(l10n.infoRegisterCase),
                  ),
                ],
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoHowItWorksStatusesTitle,
          icon: Icons.flag_outlined,
          body: titledList(statuses),
        ),
        InfoSection(
          title: l10n.infoHowItWorksSightingsTitle,
          icon: Icons.place_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoHowItWorksSightingsBody, style: text.bodyLarge),
              const SizedBox(height: 8),
              Text(l10n.infoHowItWorksScoreBody, style: text.bodyLarge),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoHowItWorksPortalTitle,
          icon: Icons.near_me_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoHowItWorksPortalBody, style: text.bodyLarge),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('how-portal-link'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => context.go(const AppRoute.portal().location),
                child: Text(l10n.infoHowItWorksPortalLink),
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoHowItWorksRolesTitle,
          icon: Icons.groups_outlined,
          body: table,
        ),
      ],
    );
  }
}
