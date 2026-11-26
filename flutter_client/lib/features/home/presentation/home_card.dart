import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// One item of the Home carousel.
///
/// Read-only public items show only photo, name and status. Staff cards add
/// the likely-match chip and reporter cards add the report-sighting button.
/// The content sits in a non-scrollable scroll view so a bounded height or a
/// large text scale never raises a layout overflow.
class HomeCard extends StatelessWidget {
  const HomeCard({
    super.key,
    required this.item,
    required this.mode,
    this.photoWidth = kPortalDefaultPhotoWidth,
    this.onReportSighting,
  });

  final HomeCardItem item;
  final HomeMode mode;

  /// Width of the photo box, equal for every card.
  final double photoWidth;

  /// Called by the report-sighting button (reporter mode only).
  final VoidCallback? onReportSighting;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final bool readOnly = item.isPublicReadOnly;
    final int likely = item.likelyMatchCount ?? 0;
    final bool showLikely = !readOnly && mode == HomeMode.staff && showLikelyMatch(item.likelyMatchCount);
    final bool showReport = !readOnly && mode == HomeMode.reporter;
    final String statusLabel = portalStatusLabel(l10n, item.status);
    final String label = showLikely
        ? l10n.homeCardSemanticsLikely(item.fullName, statusLabel, likely)
        : l10n.homeCardSemantics(item.fullName, statusLabel);

    return ClipRect(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              label: label,
              button: true,
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: photoWidth,
                    child: CasePhoto(
                      photoUrl: item.photoUrl,
                      height: math.min(photoWidth * kPortalPhotoAspect, kPortalPhotoMaxHeight),
                      fit: BoxFit.contain,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(item.fullName, style: text.titleMedium),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: <Widget>[
                            Chip(
                              key: Key('home-status-${item.caseId}'),
                              label: Text(statusLabel),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (showLikely)
                              Chip(
                                key: Key('home-likely-match-${item.caseId}'),
                                avatar: const Icon(Icons.star, size: 18),
                                label: Text(l10n.homeLikelyMatchCount(likely)),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (showReport)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: FilledButton.tonal(
                  key: Key('home-report-sighting-${item.caseId}'),
                  onPressed: onReportSighting,
                  child: Text(l10n.homeReportSighting),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
