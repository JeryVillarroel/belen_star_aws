import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'info_page_layout.dart';
import 'info_source_ref.dart';

/// Source keys cited by the guide page (same for both languages).
const List<String> guidePageSourceKeys = [
  'mn-dps-dont-wait',
  'search-investigations-24h',
  'crime-solvers-central-checklist',
  'florida-themis-checklist',
];

/// "What to do if someone goes missing" (Req 5).
class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  static const int _stepCount = 8;

  /// Checklist marks live only in this widget state (Req 5.10).
  final List<bool> _done = List<bool>.filled(_stepCount, false);

  List<(String, String)> _steps(AppLocalizations l) => [
        (l.infoGuideStep1Title, l.infoGuideStep1Body),
        (l.infoGuideStep2Title, l.infoGuideStep2Body),
        (l.infoGuideStep3Title, l.infoGuideStep3Body),
        (l.infoGuideStep4Title, l.infoGuideStep4Body),
        (l.infoGuideStep5Title, l.infoGuideStep5Body),
        (l.infoGuideStep6Title, l.infoGuideStep6Body),
        (l.infoGuideStep7Title, l.infoGuideStep7Body),
        (l.infoGuideStep8Title, l.infoGuideStep8Body),
      ];

  List<String> _prepare(AppLocalizations l) => [
        l.infoGuidePrepareItem1,
        l.infoGuidePrepareItem2,
        l.infoGuidePrepareItem3,
        l.infoGuidePrepareItem4,
        l.infoGuidePrepareItem5,
        l.infoGuidePrepareItem6,
        l.infoGuidePrepareItem7,
        l.infoGuidePrepareItem8,
        l.infoGuidePrepareItem9,
        l.infoGuidePrepareItem10,
        l.infoGuidePrepareItem11,
        l.infoGuidePrepareItem12,
      ];

  void _registerCase(BuildContext context) {
    final auth = context.read<AuthBloc>().state;
    final target = auth is Authenticated &&
            auth.groups.contains(ProfileGroup.denunciante)
        ? const AppRoute.caseNew()
        : AppRoute.login(returnTo: const AppRoute.caseNew().location);
    context.go(target.location);
  }

  Widget _bullets(List<String> items, {bool numbered = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(numbered ? '${i + 1}.' : '\u2022'),
                  ),
                  Expanded(child: Text(items[i])),
                ],
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final steps = _steps(l10n);

    final noWait = Card(
      key: const Key('guide-no-wait'),
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(Icons.warning_amber_rounded,
                      color: theme.colorScheme.onErrorContainer),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.infoGuideNoWaitTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.infoGuideNoWaitBody,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ],
        ),
      ),
    );

    return InfoPageLayout(
      title: l10n.infoGuideTitle,
      summary: l10n.infoGuideSummary,
      heroBanner: noWait,
      sources: InfoReferenceRegistry.byKeys(guidePageSourceKeys),
      sections: [
        InfoSection(
          title: l10n.infoGuideUrgentTitle,
          icon: Icons.priority_high,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoGuideUrgentBody),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('guide-urgent-link'),
                onPressed: () =>
                    context.go(const AppRoute.infoResources().location),
                icon: const Icon(Icons.phone_in_talk_outlined),
                label: Text(l10n.infoGuideUrgentLink),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoGuideStepsTitle,
          icon: Icons.format_list_numbered,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 28, child: Text('${i + 1}.')),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(steps[i].$1,
                                style: theme.textTheme.titleMedium),
                            Text(steps[i].$2),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoGuidePrepareTitle,
          icon: Icons.fact_check_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoGuidePrepareIntro),
              const SizedBox(height: 8),
              _bullets(_prepare(l10n)),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoGuideAvoidTitle,
          icon: Icons.block,
          body: _bullets([
            l10n.infoGuideAvoidItem1,
            l10n.infoGuideAvoidItem2,
            l10n.infoGuideAvoidItem3,
          ]),
        ),
        InfoSection(
          title: l10n.infoGuideAccountTitle,
          icon: Icons.account_circle_outlined,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoGuideAccountBody),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('guide-register-case'),
                onPressed: () => _registerCase(context),
                icon: const Icon(Icons.add),
                label: Text(l10n.infoRegisterCase),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ],
          ),
        ),
        InfoSection(
          title: l10n.infoGuideAfterTitle,
          icon: Icons.check_circle_outline,
          body: _bullets([
            l10n.infoGuideAfterItem1,
            l10n.infoGuideAfterItem2,
            l10n.infoGuideAfterItem3,
          ]),
        ),
        InfoSection(
          title: l10n.infoGuideChecklistTitle,
          icon: Icons.checklist,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoGuideChecklistHint),
              for (var i = 0; i < steps.length; i++)
                Semantics(
                  label: l10n.infoGuideChecklistItemLabel(steps[i].$1),
                  child: CheckboxListTile(
                    key: Key('guide-check-$i'),
                    value: _done[i],
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: ExcludeSemantics(child: Text(steps[i].$1)),
                    onChanged: (v) => setState(() => _done[i] = v ?? false),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
