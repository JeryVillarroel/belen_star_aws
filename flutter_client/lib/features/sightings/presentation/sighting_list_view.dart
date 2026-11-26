import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/theme/brand_colors.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/sightings/bloc/sighting_list_bloc.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Explanation of a sighting media analysis status (Req 13.9). Null when the
/// media has no status to explain.
String? sightingMediaStatusText(AppLocalizations l, String status) {
  if (status.isEmpty) return null;
  return switch (status) {
    'VIDEO_PENDIENTE_REVISION_MANUAL' => l.sightingsMediaVideoPending,
    'SIN_ROSTRO_DETECTADO' => l.sightingsMediaNoFace,
    'CASO_SIN_FOTO_PRINCIPAL' => l.sightingsMediaNoMainPhoto,
    'ERROR_ANALISIS' => l.sightingsMediaAnalysisError,
    _ => l.sightingsMediaStatusOther(status),
  };
}

/// Text of the match score, or the not-available statement (Req 13.10).
String sightingScoreText(AppLocalizations l, double? score) => score == null
    ? l.sightingsScoreNA
    : l.sightingsScore(score.toStringAsFixed(1));

/// Sighting list of a case, newest first (Req 13.7 to 13.10, 13.12).
/// Needs a [SightingListBloc] in the widget tree.
class SightingListView extends StatelessWidget {
  const SightingListView({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    return BlocBuilder<SightingListBloc, SightingListState>(
      builder: (BuildContext context, SightingListState s) {
        switch (s.status) {
          case SightingListStatus.initial:
          case SightingListStatus.loading:
            return const Center(
                child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator()));
          case SightingListStatus.forbidden:
            return _Message(l.sightingsNotAvailable);
          case SightingListStatus.failure:
            return Column(children: <Widget>[
              _Message(l.sightingsLoadFailed),
              TextButton(
                onPressed: () =>
                    context.read<SightingListBloc>().add(const Loaded()),
                child: Text(l.actionRetry),
              ),
            ]);
          case SightingListStatus.loaded:
            if (s.sightings.isEmpty) return _Message(l.sightingsEmpty);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final Sighting x in s.sightings)
                  SightingTile(key: ValueKey<String>(x.sightingId), sighting: x),
              ],
            );
        }
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(16), child: Text(text));
}

/// One sighting: time, description, Match_Score, coordinates, reporter,
/// media status labels, and the likely-match badge.
class SightingTile extends StatelessWidget {
  const SightingTile({super.key, required this.sighting});

  final Sighting sighting;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    final Sighting x = sighting;
    final TimeDisplay time = timeDisplay(x.effectiveTime);
    final Color accent = theme.brightness == Brightness.dark
        ? BrandColors.brightOrange
        : BrandColors.warmOrange;
    final String who = <String>[
      if (x.reporter.name != null && x.reporter.name!.isNotEmpty)
        x.reporter.name!,
      if (x.reporter.email.isNotEmpty) x.reporter.email,
      if (x.reporter.phone.isNotEmpty) x.reporter.phone,
    ].join(' · ');
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: x.likelyMatch
            ? BorderSide(color: accent, width: 2)
            : BorderSide(color: theme.dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Tooltip(
                message: time.utcIso,
                child: Text(time.local, style: theme.textTheme.titleSmall),
              ),
              const Spacer(),
              if (x.likelyMatch)
                Chip(
                  avatar: Icon(Icons.verified, size: 18, color: accent),
                  label: Text(l.sightingsLikelyMatch),
                  side: BorderSide(color: accent),
                ),
            ]),
            const SizedBox(height: 4),
            Text(x.description),
            const SizedBox(height: 4),
            Text(sightingScoreText(l, x.matchScore),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            Text(l.sightingsCoordinates(
                x.lat.toStringAsFixed(5), x.lon.toStringAsFixed(5))),
            if (x.address != null && x.address!.isNotEmpty) Text(x.address!),
            if (who.isNotEmpty) Text(l.sightingsReporter(who)),
            for (final SightingMedia m in x.media)
              _MediaRow(media: m, label: sightingMediaStatusText(l, m.status)),
          ],
        ),
      ),
    );
  }
}

class _MediaRow extends StatelessWidget {
  const _MediaRow({required this.media, required this.label});
  final SightingMedia media;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final bool hasUrl = media.url.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (hasUrl)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                media.url,
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(
                    width: 72, height: 72, child: Icon(Icons.broken_image)),
              ),
            ),
          if (label != null)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(children: <Widget>[
                  const Icon(Icons.info_outline, size: 16),
                  const SizedBox(width: 4),
                  Expanded(child: Text(label!)),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
