import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Text of the Match_Score of [s], or the not-available statement (Req 9.16).
String sightingScoreText(AppLocalizations l10n, Sighting s) =>
    s.matchScore == null
    ? l10n.mapScoreNotAvailable
    : l10n.mapScore('${s.matchScore}');

/// Semantic label of a Sighting_Marker with type, time, and coordinates
/// (Req 9.29).
String sightingSemanticLabel(AppLocalizations l10n, Sighting s, {int? order}) {
  final type = s.likelyMatch
      ? '${l10n.mapSightingType} (${l10n.mapLikelyMatch})'
      : l10n.mapSightingType;
  return markerSemanticLabel(
    typeLabel: type,
    lat: s.lat,
    lon: s.lon,
    time: s.effectiveTime,
    order: order,
  );
}

/// Sighting_List of the Case_Map screen. Shows time, description,
/// Match_Score, and coordinates of each visible Sighting, so every marker has
/// a text equivalent (Req 9.28). Selecting an item selects its marker; a
/// marker selection scrolls to its item (Req 9.17).
class CaseMapSightingList extends StatefulWidget {
  const CaseMapSightingList({super.key});

  @override
  State<CaseMapSightingList> createState() => CaseMapSightingListState();
}

class CaseMapSightingListState extends State<CaseMapSightingList> {
  final Map<String, GlobalKey> _keys = {};

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  /// Scrolls the item of [sightingId] into view.
  void scrollTo(String sightingId) {
    final ctx = _keys[sightingId]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.1,
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocConsumer<CaseMapBloc, CaseMapState>(
      listenWhen: (p, c) =>
          p.selectedId != c.selectedId &&
          c.selectedId != null &&
          c.selectionSource == SelectionSource.map,
      listener: (context, state) {
        final id = state.selectedId!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) scrollTo(id);
        });
      },
      builder: (context, state) {
        final children = <Widget>[
          Text(
            l10n.mapListTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
        ];
        if (state.visible.isEmpty) {
          children.add(
            Text(
              state.sightings.isEmpty
                  ? l10n.mapEmpty
                  : l10n.mapListEmptyFiltered,
              key: const Key('map-list-empty'),
            ),
          );
        } else {
          for (var i = 0; i < state.visible.length; i++) {
            final s = state.visible[i];
            children.add(
              _Item(
                key: _keyFor(s.sightingId),
                sighting: s,
                order: i + 1,
                showOrder: state.showPath,
                selected: s.sightingId == state.selectedId,
                onTap: () => context.read<CaseMapBloc>().add(
                  ListItemSelected(s.sightingId),
                ),
              ),
            );
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        );
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    super.key,
    required this.sighting,
    required this.order,
    required this.showOrder,
    required this.selected,
    required this.onTap,
  });

  final Sighting sighting;
  final int order;
  final bool showOrder;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final s = sighting;
    final t = timeDisplay(s.effectiveTime);
    final desc = s.description.isEmpty ? l10n.mapNoDescription : s.description;
    return Card(
      key: Key('map-list-item-${s.sightingId}'),
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? scheme.secondary : Colors.transparent,
          width: 2,
        ),
      ),
      color: selected
          ? scheme.secondaryContainer.withValues(alpha: 0.35)
          : null,
      child: Semantics(
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (showOrder)
                        Text(
                          '#$order',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      Tooltip(
                        message: t.utcIso,
                        child: Text(
                          t.local,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (s.likelyMatch)
                        Chip(
                          label: Text(l10n.mapLikelyMatch),
                          avatar: const Icon(Icons.star, size: 16),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(desc),
                  const SizedBox(height: 4),
                  Text(
                    sightingScoreText(l10n, s),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '${s.lat.toStringAsFixed(5)}, ${s.lon.toStringAsFixed(5)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
