import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:belen_star/app_wiring/url_opener.dart';
import 'package:belen_star/l10n/app_localizations.dart';

import '../../bloc/info_content_cubit.dart';
import '../../data/emergency_contact.dart';
import '../info_helpers.dart';
import '../info_page_layout.dart';
import '../info_source_ref.dart';

/// Source keys cited by the resources page (Req 23.3). Language independent.
const List<String> resourcesPageSourceKeys = [
  'eu-emergency',
  'ifrc-psychosocial-missing-family',
  'icrc-human-cost-not-knowing',
];

/// Emergency contacts and support resources (Req 9).
///
/// Reads the [InfoContentCubit] provided by the route builder.
class ResourcesPage extends StatelessWidget {
  const ResourcesPage({
    super.key,
    this.onCall = openPhoneLink,
    this.onOpenUrl = openExternalUrl,
  });

  /// Starts a `tel:` call; replaceable in tests.
  final void Function(String phone) onCall;

  /// Opens an external link in a new tab (noopener,noreferrer).
  final void Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode == 'es'
        ? 'es'
        : 'en';
    return BlocBuilder<InfoContentCubit, InfoContentState>(
      builder: (context, state) {
        final contacts = state.content?.contacts ?? const <EmergencyContact>[];
        final loading = state.status == InfoContentStatus.loading;
        final failed =
            state.status == InfoContentStatus.errorWithCache ||
            state.status == InfoContentStatus.errorWithFallback;
        final support = contacts
            .where((c) => c.category == 'EMOTIONAL_SUPPORT')
            .toList();
        final directory = contacts
            .where((c) => c.category != 'EMOTIONAL_SUPPORT')
            .toList();
        final reviewed = lastReviewed(contacts);
        return InfoPageLayout(
          title: l10n.infoResourcesTitle,
          summary: l10n.infoResourcesSummary,
          heroBanner: Text(
            l10n.infoResourcesIntro,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          sources: InfoReferenceRegistry.byKeys(resourcesPageSourceKeys),
          sections: [
            InfoSection(
              title: l10n.infoResourcesContactsTitle,
              icon: Icons.phone_in_talk_outlined,
              body: _ContactsBody(
                l10n: l10n,
                lang: lang,
                loading: loading,
                failed: failed,
                directory: directory,
                country: state.country,
                allContacts: contacts,
                reviewed: reviewed,
                onRetry: () => context.read<InfoContentCubit>().retry(),
                onCall: onCall,
                onOpenUrl: onOpenUrl,
              ),
            ),
            InfoSection(
              title: l10n.infoResourcesNoServiceTitle,
              icon: Icons.info_outline,
              body: Text(
                l10n.infoResourcesNoServiceBody,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            InfoSection(
              title: l10n.infoResourcesAmbiguousTitle,
              icon: Icons.favorite_border,
              body: Text(
                l10n.infoResourcesAmbiguousBody,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            InfoSection(
              title: l10n.infoResourcesSupportTitle,
              icon: Icons.support_agent_outlined,
              body: loading && support.isEmpty
                  ? const _Loading()
                  : support.isEmpty
                  ? Text(
                      l10n.infoResourcesSupportEmpty,
                      style: Theme.of(context).textTheme.bodyLarge,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final c in support)
                          _ContactTile(
                            contact: c,
                            l10n: l10n,
                            lang: lang,
                            onCall: onCall,
                            onOpenUrl: onOpenUrl,
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      liveRegion: true,
      label: l10n.infoResourcesLoading,
      child: Row(
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(l10n.infoResourcesLoading)),
        ],
      ),
    );
  }
}

class _ContactsBody extends StatelessWidget {
  const _ContactsBody({
    required this.l10n,
    required this.lang,
    required this.loading,
    required this.failed,
    required this.directory,
    required this.allContacts,
    required this.country,
    required this.reviewed,
    required this.onRetry,
    required this.onCall,
    required this.onOpenUrl,
  });

  final AppLocalizations l10n;
  final String lang;
  final bool loading;
  final bool failed;
  final List<EmergencyContact> directory;
  final List<EmergencyContact> allContacts;
  final String? country;
  final String? reviewed;
  final VoidCallback onRetry;
  final void Function(String) onCall;
  final void Function(String) onOpenUrl;

  String _region(String code) => switch (code.toUpperCase()) {
    'US' => l10n.infoResourcesRegionUS,
    'BO' => l10n.infoResourcesRegionBO,
    'INTL' => l10n.infoResourcesRegionINTL,
    _ => code.toUpperCase(),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = groupContacts(directory, country);
    final viewer = country?.toUpperCase();
    final noCountryContacts =
        viewer != null &&
        viewer != 'INTL' &&
        !directory.any((c) => c.countryCode.toUpperCase() == viewer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loading) ...[const _Loading(), const SizedBox(height: 12)],
        if (failed) ...[
          Semantics(
            liveRegion: true,
            child: Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      l10n.infoResourcesErrorNotice,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    TextButton(
                      key: const Key('info-retry'),
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(l10n.infoRetry),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (hasExampleContacts(allContacts)) ...[
          Semantics(
            container: true,
            child: Text(
              l10n.infoExampleNotice,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (noCountryContacts && !loading) ...[
          Text(
            l10n.infoResourcesEmptyCountry,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
        ],
        for (final e in groups.entries) ...[
          Semantics(
            header: true,
            child: Text(_region(e.key), style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 4),
          for (final c in e.value)
            _ContactTile(
              contact: c,
              l10n: l10n,
              lang: lang,
              onCall: onCall,
              onOpenUrl: onOpenUrl,
            ),
          const SizedBox(height: 12),
        ],
        if (reviewed != null)
          Text(
            l10n.infoLastReviewed(reviewed!),
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.l10n,
    required this.lang,
    required this.onCall,
    required this.onOpenUrl,
  });

  final EmergencyContact contact;
  final AppLocalizations l10n;
  final String lang;
  final void Function(String) onCall;
  final void Function(String) onOpenUrl;

  String _category(String c) => switch (c) {
    'POLICE' => l10n.infoResourcesCategoryPolice,
    'EMERGENCY' => l10n.infoResourcesCategoryEmergency,
    'CHILD_HELPLINE' => l10n.infoResourcesCategoryChildHelpline,
    'EMOTIONAL_SUPPORT' => l10n.infoResourcesCategoryEmotionalSupport,
    _ => c,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = contact;
    final name = localizedText(c.nameEs, c.nameEn, lang) ?? c.contactId;
    final notes = localizedText(c.notesEs, c.notesEn, lang);
    final link = TextStyle(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
    );
    final sourceName = c.sourceName;
    final sourceUrl = c.sourceUrl;
    final verified = c.verifiedAt;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(name, style: theme.textTheme.titleSmall),
              Text(_category(c.category), style: theme.textTheme.bodySmall),
              if (c.isExample)
                Chip(
                  key: ValueKey('example-badge-${c.contactId}'),
                  label: Text(l10n.infoExampleBadge),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          if (notes != null) Text(notes, style: theme.textTheme.bodyMedium),
          if (c.phone != null)
            Semantics(
              link: true,
              label: l10n.infoResourcesCallHint(name),
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('call-${c.contactId}'),
                onTap: () => onCall(c.phone!),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(c.phone!, style: link),
                  ),
                ),
              ),
            ),
          if (c.url != null)
            Semantics(
              link: true,
              label: l10n.infoResourcesOpenLinkHint(name),
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('link-${c.contactId}'),
                onTap: () => onOpenUrl(c.url!),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(c.url!, style: link),
                  ),
                ),
              ),
            ),
          if (sourceName != null || verified != null)
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${l10n.infoResourcesSourceLabel}:',
                  style: theme.textTheme.bodySmall,
                ),
                if (sourceName != null && sourceUrl != null)
                  Semantics(
                    link: true,
                    child: InkWell(
                      key: ValueKey('source-${c.contactId}'),
                      onTap: () => onOpenUrl(sourceUrl),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          widthFactor: 1,
                          child: Text(sourceName, style: link),
                        ),
                      ),
                    ),
                  )
                else if (sourceName != null)
                  Text(sourceName, style: theme.textTheme.bodySmall),
                if (verified != null)
                  Text(
                    l10n.infoLastReviewed(verified),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
