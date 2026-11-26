import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import '../faq_search.dart';
import '../info_page_layout.dart';

/// FAQ page (Req 10): grouped, expandable, searchable questions.
class FaqPage extends StatefulWidget {
  const FaqPage({super.key});

  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;

    final qa = <int, (String, String)>{
      1: (l10n.infoFaqQ1Question, l10n.infoFaqQ1Answer),
      2: (l10n.infoFaqQ2Question, l10n.infoFaqQ2Answer),
      3: (l10n.infoFaqQ3Question, l10n.infoFaqQ3Answer),
      4: (l10n.infoFaqQ4Question, l10n.infoFaqQ4Answer),
      5: (l10n.infoFaqQ5Question, l10n.infoFaqQ5Answer),
      6: (l10n.infoFaqQ6Question, l10n.infoFaqQ6Answer),
      7: (l10n.infoFaqQ7Question, l10n.infoFaqQ7Answer),
    };
    final groups = <(String, List<int>)>[
      (l10n.infoFaqGroup1Title, [1]),
      (l10n.infoFaqGroup2Title, [2, 3, 7]),
      (l10n.infoFaqGroup3Title, [6]),
      (l10n.infoFaqGroup4Title, [4]),
      (l10n.infoFaqGroup5Title, [5]),
    ];

    final sections = <InfoSection>[];
    for (final g in groups) {
      final ids = g.$2.where((i) {
        final e = qa[i]!;
        return faqMatches(_query, e.$1) || faqMatches(_query, e.$2);
      }).toList();
      if (ids.isEmpty) continue;
      sections.add(
        InfoSection(
          title: g.$1,
          body: Column(
            children: [
              for (final i in ids)
                ExpansionTile(
                  key: Key('faq-item-$i'),
                  title: Text(
                    qa[i]!.$1,
                    style: text.titleMedium,
                  ),
                  expandedAlignment: Alignment.centerLeft,
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [Text(qa[i]!.$2, style: text.bodyLarge)],
                ),
            ],
          ),
        ),
      );
    }

    if (sections.isEmpty) {
      sections.add(
        InfoSection(
          title: l10n.infoFaqSearchLabel,
          body: Column(
            key: const Key('faq-no-results'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoFaqNoResults, style: text.bodyLarge),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('faq-no-results-contact'),
                  onPressed: () =>
                      context.go(const AppRoute.infoContact().location),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: Text(l10n.infoFaqNoResultsContactLink),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return InfoPageLayout(
      title: l10n.infoFaqTitle,
      summary: l10n.infoFaqSummary,
      heroBanner: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.infoFaqIntro, style: text.bodyLarge),
          const SizedBox(height: 12),
          TextField(
            key: const Key('faq-search'),
            decoration: InputDecoration(
              labelText: l10n.infoFaqSearchLabel,
              hintText: l10n.infoFaqSearchHint,
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ],
      ),
      sections: sections,
    );
  }
}
