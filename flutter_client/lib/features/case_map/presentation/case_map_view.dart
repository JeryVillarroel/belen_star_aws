import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/config/tile_url.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/layout/breakpoints.dart';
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

/// Open animation of the Detail_Sheet, at most 300 ms (Req 8.11).
const Duration kSheetDuration = Duration(milliseconds: 200);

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
    bloc.add(
      FilterChanged(
        SightingFilter(
          kind: FilterKind.custom,
          from: DateTime(
            range.start.year,
            range.start.month,
            range.start.day,
          ).toUtc(),
          to: DateTime(
            range.end.year,
            range.end.month,
            range.end.day,
            23,
            59,
            59,
            999,
          ).toUtc(),
        ),
      ),
    );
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
        final customLabel =
            (f.kind == FilterKind.custom && f.from != null && f.to != null)
            ? l10n.mapFilterRange(_day(f.from!), _day(f.to!))
            : l10n.mapFilterCustom;
        final tokens = appTokensOf(context);
        return Semantics(
          container: true,
          label: l10n.mapFilterLabel,
          // Opaque overlay surface: no translucent scrim over the tiles.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.mapOverlaySurface,
              borderRadius: AppTokens.radius12,
              border: Border.all(color: tokens.mapOverlayBorder),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppTokens.space12,
                vertical: AppTokens.space8,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: tokens.onMapOverlay),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: tokens.onMapOverlay),
                  child: Wrap(
                    spacing: AppTokens.space8,
                    runSpacing: AppTokens.space4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      chip('map-filter-all', l10n.mapFilterAll, FilterKind.all),
                      chip(
                        'map-filter-24h',
                        l10n.mapFilter24h,
                        FilterKind.last24h,
                      ),
                      chip(
                        'map-filter-7d',
                        l10n.mapFilter7d,
                        FilterKind.last7d,
                      ),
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
                ),
              ),
            ),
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
    final double height = widget.mapHeight < kMapMinHeight
        ? kMapMinHeight
        : widget.mapHeight;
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
          const SizedBox(height: AppTokens.space8),
          SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: AppTokens.radius12,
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
    final tokens = appTokensOf(context);
    final brightness = theme.brightness;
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

    final pathPoints = [for (final m in state.path) LatLng(m.lat, m.lon)];

    final tileLayer = TileLayer(
      key: ValueKey(tileUrlFor(brightness)),
      urlTemplate: tileUrlFor(brightness),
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
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: pathPoints,
                        strokeWidth: 3,
                        color: tokens.pathLine,
                      ),
                    ],
                  ),
                MarkerLayer(markers: mapMarkers),
                RichAttributionWidget(
                  key: const Key('map-attribution'),
                  alignment: AttributionAlignment.bottomRight,
                  showFlutterMapAttribution: false,
                  popupBackgroundColor: tokens.mapOverlaySurface,
                  attributions: [
                    TextSourceAttribution(
                      AppConfig.tileAttribution,
                      textStyle: TextStyle(color: tokens.onMapOverlay),
                    ),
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
              color: tokens.mapOverlaySurface,
              border: Border.all(color: tokens.mapOverlayBorder),
              borderRadius: const BorderRadiusDirectional.only(
                topEnd: Radius.circular(8),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                AppConfig.tileAttribution,
                key: const Key('map-attribution-text'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: tokens.onMapOverlay,
                ),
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
              color: tokens.tilesErrorSurface,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Icon(Icons.map_outlined, color: tokens.onTilesError),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.mapTilesUnavailable,
                        style: TextStyle(color: tokens.onTilesError),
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
              color: tokens.mapOverlaySurface,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  l10n.mapEmpty,
                  style: TextStyle(color: tokens.onMapOverlay),
                ),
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

  Marker _sightingMarker(
    BuildContext context,
    CaseMapBloc bloc,
    CaseMapState state,
    MapMarker m,
    Sighting s,
    AppLocalizations l10n,
  ) {
    final style = markerStyleFor(m, showPath: state.showPath);
    final box = style.size < kMarkerMinTarget ? kMarkerMinTarget : style.size;
    return Marker(
      point: LatLng(s.lat, s.lon),
      width: box,
      height: box,
      rotate: false,
      child: MapMarkerButton(
        key: Key('map-marker-${s.sightingId}'),
        style: style,
        selected: s.sightingId == state.selectedId,
        semanticLabel: sightingSemanticLabel(
          l10n,
          s,
          order: state.showPath ? m.order : null,
        ),
        onActivate: () => bloc.add(MarkerSelected(s.sightingId)),
      ),
    );
  }

  /// Detail_Sheet: docked side panel at [Breakpoint.mapBesideList], bottom
  /// sheet styled surface otherwise. Opaque map overlay tokens (Req 8.5-8.7).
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
    final tokens = appTokensOf(context);
    final side = Breakpoint.of(MediaQuery.sizeOf(context).width).mapBesideList;
    final t = time == null ? null : timeDisplay(time);
    final radius = side
        ? AppTokens.radius12
        : const BorderRadius.vertical(top: Radius.circular(16));
    final sheet = DecoratedBox(
      key: key,
      decoration: BoxDecoration(
        color: tokens.mapOverlaySurface,
        borderRadius: radius,
        border: Border.all(color: tokens.mapOverlayBorder),
        boxShadow: tokens.elevation2,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppTokens.space16,
          AppTokens.space8,
          AppTokens.space4,
          AppTokens.space12,
        ),
        child: IconTheme.merge(
          data: IconThemeData(color: tokens.onMapOverlay),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: tokens.onMapOverlay),
            child: Semantics(
              liveRegion: true,
              container: true,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!side)
                      Center(
                        child: Container(
                          width: 32,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: tokens.mapOverlayBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: tokens.onMapOverlay,
                            ),
                          ),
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
    final animated = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion(context) ? Duration.zero : kSheetDuration,
      curve: Curves.easeOut,
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: sheet,
    );
    if (side) {
      return PositionedDirectional(
        start: 8,
        top: 8,
        bottom: 28,
        width: 320,
        child: Align(alignment: Alignment.topCenter, child: animated),
      );
    }
    return Positioned(
      left: 8,
      bottom: 28,
      right: 64,
      child: Align(
        alignment: Alignment.bottomLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: animated,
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
      onClose: () {
        setState(() => _popupId = null);
        context.read<CaseMapBloc>().add(const SelectionCleared());
      },
      body: [
        Text(
          desc.isEmpty ? l10n.mapNoDescription : desc,
          key: const Key('map-popup-description'),
        ),
        Text(sightingScoreText(l10n, s), key: const Key('map-popup-score')),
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
    BuildContext context,
    AppLocalizations l10n,
    MapMarker m,
  ) {
    return _summaryCard(
      context: context,
      key: const Key('map-popup-last-seen'),
      title: l10n.mapLastSeenType,
      time: m.time,
      onClose: () => setState(() => _lastSeenPopup = false),
      body: [Text('${m.lat.toStringAsFixed(5)}, ${m.lon.toStringAsFixed(5)}')],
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
