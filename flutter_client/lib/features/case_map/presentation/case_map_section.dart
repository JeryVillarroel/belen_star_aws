import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/data/case_map_repository.dart';
import 'package:belen_star/features/case_map/presentation/case_map_sighting_list.dart';
import 'package:belen_star/features/case_map/presentation/case_map_view.dart';
import 'package:belen_star/features/case_map/presentation/sighting_detail_panel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Matches `CaseMapSlotBuilder` of the case detail screen. Shows the Case_Map
/// only to staff and the Case_Owner (Req 9.10).
Widget buildCaseMapSlot(
  BuildContext context,
  CaseRecord record,
  CaseCapabilities caps,
) => CaseMapSection(
  key: ValueKey('case-map-${record.caseId}'),
  record: record,
  capabilities: caps,
);

enum _Load { loading, ready, forbidden, failure }

/// Loads the sightings of a case and shows the Case_Map with the
/// Sighting_List (Req 9.10, 9.11, 9.20, 9.21, 9.26 to 9.30).
class CaseMapSection extends StatefulWidget {
  const CaseMapSection({
    super.key,
    required this.record,
    required this.capabilities,
    this.repository,
    this.tileProvider,
  });

  final CaseRecord record;
  final CaseCapabilities capabilities;

  /// Defaults to the [CaseMapRepository] in context.
  final CaseMapRepository? repository;

  /// Optional tile source passed to [CaseMapView] (tests use a stub).
  final TileProvider? tileProvider;

  @override
  State<CaseMapSection> createState() => _CaseMapSectionState();
}

class _CaseMapSectionState extends State<CaseMapSection> {
  final CaseMapBloc _bloc = CaseMapBloc();
  final GlobalKey<CaseMapSightingListState> _listKey = GlobalKey();
  _Load _load = _Load.loading;
  Failure? _failure;

  @override
  void initState() {
    super.initState();
    if (widget.capabilities.showMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
    }
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (!mounted) return;
    final repo = widget.repository ?? context.read<CaseMapRepository>();
    setState(() => _load = _Load.loading);
    try {
      final list = await repo.sightings(widget.record.caseId);
      if (!mounted) return;
      final d = widget.record.data;
      _bloc.add(
        Loaded(
          lastSeen: MapMarker(
            kind: MarkerKind.lastSeen,
            lat: d.lat,
            lon: d.lon,
            time: d.lastSeenAt,
          ),
          sightings: List<Sighting>.unmodifiable(list),
        ),
      );
      setState(() => _load = _Load.ready);
    } on ForbiddenFailure {
      if (mounted) setState(() => _load = _Load.forbidden);
    } on NotAvailableFailure {
      if (mounted) setState(() => _load = _Load.forbidden);
    } on Failure catch (f) {
      if (mounted) {
        setState(() {
          _load = _Load.failure;
          _failure = f;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only staff and the owner see the map (Req 9.10).
    if (!widget.capabilities.showMap) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    switch (_load) {
      case _Load.loading:
        return const _MapSkeleton();
      case _Load.forbidden:
        return Card(
          key: const Key('map-not-available'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.lock_outline),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.casesNotAvailable)),
              ],
            ),
          ),
        );
      case _Load.failure:
        return Card(
          key: const Key('map-load-error'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_failure?.message ?? l10n.commonError),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _fetch,
                  child: Text(l10n.actionRetry),
                ),
              ],
            ),
          ),
        );
      case _Load.ready:
        return BlocProvider.value(
          value: _bloc,
          child: _Ready(listKey: _listKey, tileProvider: widget.tileProvider),
        );
    }
  }
}

class _MapSkeleton extends StatelessWidget {
  const _MapSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    key: Key('map-skeleton'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SkeletonBox(height: 32),
      SizedBox(height: 8),
      SkeletonBox(
        height: kMapMinHeight,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      SizedBox(height: 8),
      SkeletonBox(height: 72),
    ],
  );
}

class _Ready extends StatelessWidget {
  const _Ready({required this.listKey, this.tileProvider});

  final GlobalKey<CaseMapSightingListState> listKey;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    // The Breakpoint is derived from the viewport width (Req 9.27).
    final bp = Breakpoint.of(MediaQuery.sizeOf(context).width);
    final beside = bp.mapBesideList;
    final double mapHeight = beside ? 480 : 360;

    final map = CaseMapView(
      mapHeight: mapHeight,
      onViewInList: (id) => listKey.currentState?.scrollTo(id),
      tileProvider: tileProvider,
    );
    final list = CaseMapSightingList(key: listKey);
    final panel = _SelectedSightingPanel(scrollIntoView: !beside);

    if (beside) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [map, panel],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: mapHeight + 56,
              child: SingleChildScrollView(child: list),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [map, panel, const SizedBox(height: 16), list],
    );
  }
}

/// Resolves the selected sighting from the bloc and shows its detail panel
/// below the map. Reserves no space when nothing is selected (Req 1.3, 2.5).
class _SelectedSightingPanel extends StatefulWidget {
  const _SelectedSightingPanel({required this.scrollIntoView});

  /// True in the Narrow_Layout, where the panel is scrolled into view when a
  /// selection appears (Req 2.6).
  final bool scrollIntoView;

  @override
  State<_SelectedSightingPanel> createState() => _SelectedSightingPanelState();
}

class _SelectedSightingPanelState extends State<_SelectedSightingPanel> {
  final GlobalKey _panelKey = GlobalKey();

  static Sighting? _resolve(CaseMapState s) {
    final id = s.selectedId;
    if (id == null) return null;
    for (final x in s.visible) {
      if (x.sightingId == id) return x;
    }
    return null;
  }

  void _revealPanel() {
    final ctx = _panelKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: reduceMotion(ctx) ? Duration.zero : kPageTransitionDuration,
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CaseMapBloc, CaseMapState>(
      listenWhen: (p, c) =>
          widget.scrollIntoView &&
          p.selectedId != c.selectedId &&
          _resolve(c) != null,
      listener: (context, state) =>
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _revealPanel();
          }),
      buildWhen: (p, c) => _resolve(p) != _resolve(c),
      builder: (context, state) {
        final sighting = _resolve(state);
        if (sighting == null) return const SizedBox.shrink();
        return Padding(
          key: _panelKey,
          padding: const EdgeInsets.only(top: 16),
          child: SightingDetailPanel(
            key: ValueKey('sighting-detail-${sighting.sightingId}'),
            sighting: sighting,
            onClose: () =>
                context.read<CaseMapBloc>().add(const SelectionCleared()),
          ),
        );
      },
    );
  }
}
