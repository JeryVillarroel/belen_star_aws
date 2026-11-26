import 'package:equatable/equatable.dart';

/// A public source consulted when writing informational content.
class InfoSourceRef extends Equatable {
  const InfoSourceRef({
    required this.sourceKey,
    required this.sourceName,
    required this.sourceUrl,
    required this.consultedAt,
  });

  /// Stable key, identical to `sourceKey` in `database/seed/site-content.json`.
  final String sourceKey;
  final String sourceName;
  final String sourceUrl;

  /// Consultation date, ISO `yyyy-MM-dd`.
  final String consultedAt;

  @override
  List<Object?> get props => [sourceKey, sourceName, sourceUrl, consultedAt];
}

/// Registry of every source named in the research findings.
class InfoReferenceRegistry {
  const InfoReferenceRegistry._();

  static const List<InfoSourceRef> all = [
    InfoSourceRef(
      sourceKey: 'mn-dps-dont-wait',
      sourceName: 'Minnesota Department of Public Safety',
      sourceUrl:
          'https://dps.mn.gov/news/ojp/dont-wait-when-loved-one-goes-missing-file-report-right-away',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'search-investigations-24h',
      sourceName: 'Search Investigations',
      sourceUrl:
          'https://www.searchinvestigations.org/blog/what-to-do-first-24-hours-missing-person',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'crime-solvers-central-checklist',
      sourceName: 'Crime Solvers Central checklist',
      sourceUrl: 'https://www.crimesolverscentral.com/guides/child-is-missing',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'florida-themis-checklist',
      sourceName: 'Florida Themis Project checklist',
      sourceUrl:
          'https://floridathemisproject.org/files/1425311/themis-first-24-hours-missing-person-checklist.pdf',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'eu-emergency',
      sourceName: 'European Union',
      sourceUrl:
          'https://europa.eu/youreurope/citizens/travel/security-and-emergencies/emergency/index_en.htm',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'ncmec-is-your-child-missing',
      sourceName: 'NCMEC',
      sourceUrl: 'https://ncmec.org/gethelpnow/isyourchildmissing',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'icmec-imcd',
      sourceName: 'ICMEC',
      sourceUrl: 'https://www.icmec.org/global-missing-childrens-center/imcd/',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'fbi-ic3-psa210514',
      sourceName: 'FBI IC3',
      sourceUrl: 'https://www.ic3.gov/PSA/2021/PSA210514',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'malwarebytes-missing-person-scams',
      sourceName: 'Malwarebytes',
      sourceUrl:
          'https://www.malwarebytes.com/blog/news/2020/08/missing-person-alerts-can-be-a-prime-source-of-inspiration-for-scammers',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'missing-people-uk-online-safety',
      sourceName: 'Missing People UK',
      sourceUrl: 'https://www.missingpeople.org.uk/keeping-yourself-safe-online',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'essex-police-missing-returns',
      sourceName: 'Essex Police',
      sourceUrl:
          'https://www.essex.police.uk/advice/advice-and-information/missing-person/missing-persons/when-missing-person-returns/',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'ifrc-psychosocial-missing-family',
      sourceName: 'IFRC Psychosocial Centre',
      sourceUrl:
          'https://mhpsshub.org/wp-content/uploads/2023/05/supporting_people_with_missing_family_members_2023-2.pdf',
      consultedAt: '2026-11-25',
    ),
    InfoSourceRef(
      sourceKey: 'icrc-human-cost-not-knowing',
      sourceName: 'ICRC',
      sourceUrl:
          'https://www.icrc.org/en/article/human-cost-not-knowing-families-search-missing-loved-ones-support-icrc',
      consultedAt: '2026-11-25',
    ),
  ];

  /// Returns the source with [key], or null when unknown.
  static InfoSourceRef? byKey(String key) {
    for (final s in all) {
      if (s.sourceKey == key) return s;
    }
    return null;
  }

  /// Resolves [keys] in order, skipping unknown keys.
  static List<InfoSourceRef> byKeys(Iterable<String> keys) => [
        for (final k in keys)
          ?byKey(k),
      ];
}
