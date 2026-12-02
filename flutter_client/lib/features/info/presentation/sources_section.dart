import 'package:flutter/material.dart';

import 'package:belen_star/app_wiring/url_opener.dart';
import 'package:belen_star/core/widgets/section_header.dart';

import 'info_source_ref.dart';

/// Lists consulted sources: name, external link and consultation date.
///
/// Links open in a new tab with `noopener,noreferrer` (via [openExternalUrl]).
/// All text is passed in by the caller so the widget is locale-agnostic.
class SourcesSection extends StatelessWidget {
  const SourcesSection({
    super.key,
    required this.sources,
    required this.heading,
    required this.consultedLabel,
    this.onOpenUrl = openExternalUrl,
  });

  final List<InfoSourceRef> sources;

  /// Localized section heading.
  final String heading;

  /// Builds the localized "Consulted on (date)" text from an ISO date.
  final String Function(String date) consultedLabel;

  final void Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: heading,
            padding: const EdgeInsetsDirectional.only(bottom: 8),
          ),
          for (final s in sources)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Semantics(
                    link: true,
                    child: InkWell(
                      key: ValueKey('source-link-${s.sourceKey}'),
                      onTap: () => onOpenUrl(s.sourceUrl),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          s.sourceName,
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    consultedLabel(s.consultedAt),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
