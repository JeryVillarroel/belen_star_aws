import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/layout/motion.dart';
import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/util/marker_text.dart' show truncateDescription;
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/features/case_map/bloc/case_map_bloc.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';
import 'package:belen_star/features/case_map/bloc/map_math.dart';
import 'package:belen_star/features/case_map/presentation/case_map_markers.dart';
import 'package:belen_star/features/case_map/presentation/case_map_sighting_list.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Minimum height of the map area (Req 9.27).
const double kMapMinHeight = 280;

/// Duration of the tile style switch, at most 300 ms (Req 9.22).
const Duration kTileSwitchDuration = Duration(milliseconds: 300);

/// Time filter and path option bar of the Case_Map (Req 9.18, 9.19).
class CaseMapFilterBar extends StatelessWidget {
  const CaseMapFilterBar({super.key});

  String _day(DateTime d) => formatLocalTime(d).substring(0, 10);

  Future<void> _pickRange(BuildContext context, CaseMapBloc bloc) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (range == null) return;
    bloc.add(FilterChanged(SightingFilter(
      kind: FilterKind.custom,
      from: DateTime(range.start.year, range.start.month, range.start.day)
          .toUtc(),
      to: DateTime(
              range.end.year, range.end.month, range.end.day, 23, 59, 59, 999)
          .toUtc(),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<CaseMapBloc>();
    return BlocBuilder<CaseMapBloc, CaseMapState>(
      buildWhen: (p, c) => p.filter != c.filter || p.showPath != c.showPath,
      builder: (context, state) {
        final f = state.filter;
        Widget chip(String key, String label, FilterKind kind) => ChoiceChip(
              key: Key(key),
              label: Text(label),
              selected: f.kind == kind,
              onSelected: (_) =>
                  bloc.add(FilterChanged(SightingFilter(kind: kind))),
            );
        final customLabel = (f.kind == FilterKind.custom &&
                f.from != null &&
                f.to != null)
            ? l10n.mapFilterRange(_day(f.from!), _day(f.to!))
            : l10n.mapFilterCustom;
        return Semantics(
          container: true,
          label: l10n.mapFilterLabel,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              chip('map-filter-all', l10n.mapFilterAll, FilterKind.all),
              chip('map-filter-24h', l10n.mapFilter24h, FilterKind.last24h),
              chip('map-filter-7d', l10n.mapFilter7d, FilterKind.last7d),
              ChoiceChip(
                key: const Key('map-filter-custom'),
                label: Text(customLabel),
                selected: f.kind == FilterKind.custom,
                onSelected: (_) => _pickRange(context, bloc),
              ),
              FilterChip(
                key: const Key('map-path-toggle'),
                label: Text(l10n.mapPathToggle),
                avatar: const Icon(Icons.timeline, size: 18),
                selected: state.showPath,
                onSelected: (_) => bloc.add(const PathToggled()),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Interactive Case_Map: tiles by theme, markers, path, zoom controls,
/// selection popup, and tile error banner (Req 9.12 to 9.29).
///
/// Needs a [CaseMapBloc] above it. [onViewInList] is called when the user
/// follows the link of the summary to the Sighting_List item (Req 9.16).
class CaseMapView extends StatefulWidget {
  const CaseMapView({
    super.key,
    this.mapHeight = 360,
    this.onViewInList,
    this.tileProvider,
  });

  /// Height of the map area, at least [kMapMinHeight].
  final double mapHeight;
  final void Function(String sightingId)? onViewInList;

  /// Tile source; defaults to flutter_map's network provider. Tests pass a
  /// stub so no real tile request is made.
  final TileProvider? tileProvider;

  @override
  State<CaseMapView> createState() => _CaseMapViewState();
}

class _CaseMapViewState extends State<CaseMapView> {
  final MapController _controller = MapController();
  String? _popupId;
  bool _lastSeenPopup = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<LatLng> _points(CaseMapState s) => [
        if (s.lastSeen != null) LatLng(s.lastSeen!.lat, s.lastSeen!.lon),
        for (final x in s.visible) LatLng(x.lat, x.lon),
      ];

  CameraFit? _fitOf(CaseMapState s) {
    final b = MapMath.boundsOf(_points(s));
    if (b == null || MapMath.isSinglePoint(b)) return null;
    return CameraFit.bounds(
      bounds: b,
      padding: const EdgeInsets.all(MapMath.fitPadding),
      maxZoom: 17,
    );
  }

  /// Fits the camera to all shown markers (Req 9.13).
  void _fit(CaseMapState s) {
    final b = MapMath.boundsOf(_points(s));
    if (b == null) return;
    if (MapMath.isSinglePoint(b)) {
      _controller.move(b.center, MapMath.singlePointZoom);
    } else {
      _controller.fitCamera(_fitOf(s)!);
    }
  }

  void _zoom(double delta) {
    final cam = _controller.camera;
    _controller.move(cam.center, (cam.zoom + delta).clamp(2.0, 19.0));
  }

  void _onSelectionChanged(BuildContext context, CaseMapState s) {
    final id = s.selectedId;
    setState(() {
      _popupId = id;
      if (id != null) _lastSeenPopup = false;
    });
    if (id == null || s.selectionSource != SelectionSource.list) return;
    final match = s.visible.where((x) => x.sightingId == id);
    if (match.isEmpty) return;
    final x = match.first;
    final zoom = _controller.camera.zoom;
    _controller.move(LatLng(x.lat, x.lon), zoom < 14 ? 14 : zoom);
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CaseMapBloc>();
    final double height =
        widget.mapHeight < kMapMinHeight ? kMapMinHeight : widget.mapHeight;
    return MultiBlocListener(
      listeners: [
        BlocListener<CaseMapBloc, CaseMapState>(
          listenWhen: (p, c) => p.selectedId != c.selectedId,
          listener: _onSelectionChanged,
        ),
        BlocListener<CaseMapBloc, CaseMapState>(
          listenWhen: (p, c) => p.resetCount != c.resetCount,
          listener: (context, s) => _fit(s),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CaseMapFilterBar(),
          const SizedBox(height: 8),
          SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: BlocBuilder<CaseMapBloc, CaseMapState>(
                builder: (context, state) => _mapStack(context, bloc, state),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapStack(BuildContext context, CaseMapBloc bloc, CaseMapState state) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final lastSeen = state.lastSeen;
    final center = lastSeen == null
        ? const LatLng(0, 0)
        : LatLng(lastSeen.lat, lastSeen.lon);
    final pts = _points(state);
    final initialFit = _fitOf(state);
    final markers = state.sightingMarkerList;
    final byId = {for (final s in state.visible) s.sightingId: s};

    final mapMarkers = <Marker>[
      if (lastSeen != null)
        Marker(
          point: LatLng(lastSeen.lat, lastSeen.lon),
          width: kMarkerMinTarget,
          height: kMarkerMinTarget,
          alignment: Alignment.topCenter,
          rotate: false,
          child: MapMarkerButton(
            key: const Key('map-marker-last-seen'),
            style: markerStyleFor(lastSeen),
            selected: _lastSeenPopup,
            semanticLabel: markerSemanticLabel(
              typeLabel: l10n.mapLastSeenType,
              lat: lastSeen.lat,
              lon: lastSeen.lon,
              time: lastSeen.time,
            ),
            onActivate: () => setState(() {
              _lastSeenPopup = true;
              _popupId = null;
            }),
          ),
        ),
      for (final m in markers)
        if (byId[m.sightingId] != null)
          _sightingMarker(context, bloc, state, m, byId[m.sightingId]!, l10n),
    ];

    final pathPoints = [
      for (final m in state.path) LatLng(m.lat, m.lon),
    ];

    final tileLayer = TileLayer(
      key: ValueKey(dark ? 'tiles-dark' : 'tiles-light'),
      urlTemplate: dark ? AppConfig.tileUrlDark : AppConfig.tileUrlLight,
      subdomains: const ['a', 'b', 'c', 'd'],
      userAgentPackageName: 'belen_star',
      tileProvider: widget.tileProvider,
      errorTileCallback: (tile, error, stack) {
        if (!bloc.state.tilesFailed) bloc.add(const TilesFailed());
      },
    );

    final selectedSighting = _popupId == null ? null : byId[_popupId!];

    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            container: true,
            label: l10n.mapSemanticMap,
            child: FlutterMap(
              key: const Key('case-map'),
              mapController: _controller,
              options: MapOptions(
                initialCenter: pts.length == 1 ? pts.first : center,
                initialZoom: MapMath.singlePointZoom,
                initialCameraFit: initialFit,
                minZoom: 2,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                AnimatedSwitcher(
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : kTileSwitchDuration,
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                  child: tileLayer,
                ),
                if (pathPoints.length > 1)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: pathPoints,
                      strokeWidth: 3,
                      color: theme.colorScheme.secondary,
                    ),
                  ]),
                MarkerLayer(markers: mapMarkers),
                const RichAttributionWidget(
                  key: Key('map-attribution'),
                  alignment: AttributionAlignment.bottomRight,
                  showFlutterMapAttribution: false,
                  attributions: [
                    TextSourceAttribution(AppConfig.tileAttribution),
                  ],
                ),
              ],
            ),
          ),
        ),
        // Attribution text, visible at every zoom level (Req 9.24).
        Positioned(
          left: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(alpha: 0.8),
              borderRadius:
                  const BorderRadius.only(topRight: Radius.circular(8)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                AppConfig.tileAttribution,
                key: const Key('map-attribution-text'),
                style: theme.textTheme.labelSmall,
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: Column(
            children: [
              _MapButton(
                key: const Key('map-zoom-in'),
                icon: Icons.add,
                tooltip: l10n.mapZoomIn,
                onPressed: () => _zoom(1),
              ),
              const SizedBox(height: 4),
              _MapButton(
                key: const Key('map-zoom-out'),
                icon: Icons.remove,
                tooltip: l10n.mapZoomOut,
                onPressed: () => _zoom(-1),
              ),
              const SizedBox(height: 4),
              _MapButton(
                key: const Key('map-reset-view'),
                icon: Icons.center_focus_strong,
                tooltip: l10n.mapResetView,
                onPressed: () => bloc.add(const ResetView()),
              ),
            ],
          ),
        ),
        if (state.tilesFailed)
          Positioned(
            top: 8,
            left: 8,
            right: 64,
            child: Material(
              key: const Key('map-tiles-banner'),
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Icon(Icons.map_outlined,
                        color: theme.colorScheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.mapTilesUnavailable,
                        style: TextStyle(
                            color: theme.colorScheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (state.isEmpty)
          Positioned(
            left: 8,
            right: 64,
            bottom: 28,
            child: Material(
              key: const Key('map-empty'),
              color: theme.colorScheme.surface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(l10n.mapEmpty),
              ),
            ),
          ),
        if (selectedSighting != null)
          _popup(context, l10n, selectedSighting)
        else if (_lastSeenPopup && lastSeen != null)
          _lastSeenSummary(context, l10n, lastSeen),
      ],
    );
  }

  Marker _sightingMarker(BuildContext context, CaseMapBloc bloc,
      CaseMapState state, MapMarker m, Sighting s, AppLocalizations l10n) {
    final style = markerStyleFor(m, showPath: state.showPath);
    final box =
        style.size < kMarkerMinTarget ? kMarkerMinTarget : style.size;
    return Marker(
      point: LatLng(s.lat, s.lon),
      width: box,
      height: box,
      rotate: false,
      child: MapMarkerButton(
        key: Key('map-marker-${s.sightingId}'),
        style: style,
        selected: s.sightingId == state.selectedId,
        semanticLabel: sightingSemanticLabel(l10n, s,
            order: state.showPath ? m.order : null),
        onActivate: () => bloc.add(MarkerSelected(s.sightingId)),
      ),
    );
  }

  Widget _summaryCard({
    required BuildContext context,
    required Key key,
    required String title,
    required DateTime? time,
    required List<Widget> body,
    required VoidCallback onClose,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final t = time == null ? null : timeDisplay(time);
    return Positioned(
      left: 8,
      bottom: 28,
      right: 64,
      child: Align(
        alignment: Alignment.bottomLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Card(
            key: key,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(title, style: theme.textTheme.titleSmall),
                        ),
                        IconButton(
                          key: const Key('map-popup-close'),
                          tooltip: l10n.actionClose,
                          icon: const Icon(Icons.close),
                          onPressed: onClose,
                        ),
                      ],
                    ),
                    if (t != null)
                      Tooltip(message: t.utcIso, child: Text(t.local)),
                    ...body,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Summary of a Sighting_Marker (Req 9.16).
  Widget _popup(BuildContext context, AppLocalizations l10n, Sighting s) {
    final desc = truncateDescription(s.description);
    return _summaryCard(
      context: context,
      key: const Key('map-popup'),
      title: s.likelyMatch
          ? '${l10n.mapSightingType} (${l10n.mapLikelyMatch})'
          : l10n.mapSightingType,
      time: s.effectiveTime,
      onClose: () => setState(() => _popupId = null),
      body: [
        Text(desc.isEmpty ? l10n.mapNoDescription : desc,
            key: const Key('map-popup-description')),
        Text(sightingScoreText(l10n, s),
            key: const Key('map-popup-score')),
        TextButton(
          key: const Key('map-popup-view-in-list'),
          onPressed: widget.onViewInList == null
              ? null
              : () => widget.onViewInList!(s.sightingId),
          child: Text(l10n.mapViewInList),
        ),
      ],
    );
  }

  Widget _lastSeenSummary(
      BuildContext context, AppLocalizations l10n, MapMarker m) {
    return _summaryCard(
      context: context,
      key: const Key('map-popup-last-seen'),
      title: l10n.mapLastSeenType,
      time: m.time,
      onClose: () => setState(() => _lastSeenPopup = false),
      body: [
        Text('${m.lat.toStringAsFixed(5)}, ${m.lon.toStringAsFixed(5)}'),
      ],
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: tooltip,
        icon: Icon(icon),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: onPressed,
      );
}
