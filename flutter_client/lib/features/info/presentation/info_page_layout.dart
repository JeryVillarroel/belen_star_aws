import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import 'info_source_ref.dart';
import 'sources_section.dart';

/// One titled block of an info page. [title] is rendered as a semantic h2.
class InfoSection {
  const InfoSection({required this.title, required this.body, this.icon});

  final String title;
  final Widget body;
  final IconData? icon;
}

/// Shared layout of every info page (Req 15.4).
///
/// Provides the h1 title, optional summary and hero banner, ordered h2
/// sections, back and share controls, the sources section and the browser tab
/// title "page title - App_Name".
class InfoPageLayout extends StatelessWidget {
  const InfoPageLayout({
    super.key,
    required this.title,
    this.summary,
    required this.sections,
    this.sources = const <InfoSourceRef>[],
    this.heroBanner,
    this.pageUrl,
    this.onShare,
  });

  final String title;
  final String? summary;
  final List<InfoSection> sections;
  final List<InfoSourceRef> sources;
  final Widget? heroBanner;

  /// URL copied by the share action. Defaults to the current browser URL.
  final String? pageUrl;

  /// Test hook replacing the clipboard copy.
  final Future<void> Function(String url)? onShare;

  /// Viewport width above which the text column is capped (Req 15.3).
  static const double capThreshold = 840;

  /// Average glyph width in em; 80 characters per line at most.
  static const double _charsPerLine = 80;
  static const double _avgGlyphEm = 0.5;

  static void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(const AppRoute.portal().location);
    }
  }

  Future<void> _share(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final url = pageUrl ?? Uri.base.toString();
    try {
      if (onShare != null) {
        await onShare!(url);
      } else {
        await Clipboard.setData(ClipboardData(text: url));
      }
    } catch (_) {
      return;
    }
    messenger?.showSnackBar(SnackBar(content: Text(l10n.infoShareCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final bodySize = text.bodyLarge?.fontSize ?? 16;
    final scaledEm = MediaQuery.textScalerOf(context).scale(bodySize);
    final capWidth = _charsPerLine * _avgGlyphEm * scaledEm;

    final focusShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );

    return Title(
      title: '$title - ${l10n.appName}',
      color: theme.colorScheme.primary,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth > capThreshold;
          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton.icon(
                    key: const Key('info-back'),
                    onPressed: () => _goBack(context),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(l10n.infoBack),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      shape: focusShape,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('info-share'),
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.infoShare),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      shape: focusShape,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                headingLevel: 1,
                child: Text(title, style: text.headlineMedium),
              ),
              if (summary != null) ...[
                const SizedBox(height: 12),
                Text(summary!, style: text.bodyLarge),
              ],
              if (heroBanner != null) ...[
                const SizedBox(height: 16),
                heroBanner!,
              ],
              for (final s in sections) ...[
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  headingLevel: 2,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (s.icon != null) ...[
                        ExcludeSemantics(
                          child: Icon(s.icon, color: theme.colorScheme.primary),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(child: Text(s.title, style: text.titleLarge)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                s.body,
              ],
              if (sources.isNotEmpty) ...[
                const SizedBox(height: 32),
                SourcesSection(
                  sources: sources,
                  heading: l10n.infoSourcesTitle,
                  consultedLabel: l10n.infoSourceConsulted,
                ),
              ],
              const SizedBox(height: 32),
            ],
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide ? capWidth : double.infinity,
                ),
                child: FocusTraversalGroup(child: column),
              ),
            ),
          );
        },
      ),
    );
  }
}
