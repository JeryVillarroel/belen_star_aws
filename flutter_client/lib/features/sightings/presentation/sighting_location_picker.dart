import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/config/tile_url.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/features/sightings/data/sighting_location.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Interactive map to pick the sighting location, plus a button that uses
/// the browser location (Req 13.3). Typing coordinates stays possible in the
/// form, so a failing map never blocks the user.
class SightingLocationPicker extends StatefulWidget {
  const SightingLocationPicker({
    super.key,
    required this.onChanged,
    this.lat,
    this.lon,
    this.browserLocation = geolocatorBrowserLocation,
  });

  /// Current point, or null while no valid coordinates exist.
  final double? lat;
  final double? lon;
  final void Function(double lat, double lon) onChanged;

  /// Injectable for tests.
  final BrowserLocation browserLocation;

  @override
  State<SightingLocationPicker> createState() => _SightingLocationPickerState();
}

class _SightingLocationPickerState extends State<SightingLocationPicker> {
  static const LatLng _defaultCenter = LatLng(14.6349, -90.5069);

  final MapController _controller = MapController();
  bool _locating = false;
  bool _locationFailed = false;
  bool _tilesFailed = false;

  LatLng? get _point {
    final double? lat = widget.lat;
    final double? lon = widget.lon;
    if (lat == null || lon == null) return null;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
    return LatLng(lat, lon);
  }

  @override
  void didUpdateWidget(SightingLocationPicker old) {
    super.didUpdateWidget(old);
    final LatLng? p = _point;
    if (p != null && (old.lat != widget.lat || old.lon != widget.lon)) {
      try {
        _controller.move(p, _controller.camera.zoom);
      } catch (_) {
        // The map is not ready yet; it starts at the point anyway.
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationFailed = false;
    });
    final ({double lat, double lon})? pos = await widget.browserLocation();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locationFailed = pos == null;
    });
    if (pos != null) widget.onChanged(pos.lat, pos.lon);
  }

  void _zoom(double delta) {
    try {
      _controller.move(
          _controller.camera.center, _controller.camera.zoom + delta);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    final tokens = appTokensOf(context);
    final LatLng? point = _point;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            OutlinedButton.icon(
              icon: _locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: Text(l.sightingsUseMyLocation),
              onPressed: _locating ? null : _useMyLocation,
            ),
            Text(l.sightingsMapHint, style: theme.textTheme.bodySmall),
          ],
        ),
        if (_locationFailed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l.sightingsLocationUnavailable,
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 8),
        if (_tilesFailed)
          Text(l.sightingsMapUnavailable)
        else
          Semantics(
            label: l.sightingsMapLabel,
            child: SizedBox(
              height: 280,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  children: <Widget>[
                    FlutterMap(
                      mapController: _controller,
                      options: MapOptions(
                        initialCenter: point ?? _defaultCenter,
                        initialZoom: point == null ? 6 : 14,
                        onTap: (TapPosition _, LatLng p) =>
                            widget.onChanged(p.latitude, p.longitude),
                      ),
                      children: <Widget>[
                        TileLayer(
                          urlTemplate: tileUrlFor(theme.brightness),
                          subdomains: const <String>['a', 'b', 'c', 'd'],
                          userAgentPackageName: 'belen_star',
                          errorTileCallback: (_, _, _) {
                            if (!_tilesFailed && mounted) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  setState(() => _tilesFailed = true);
                                }
                              });
                            }
                          },
                        ),
                        if (point != null)
                          MarkerLayer(markers: <Marker>[
                            Marker(
                              point: point,
                              width: 40,
                              height: 40,
                              alignment: Alignment.topCenter,
                              child: Icon(Icons.location_on,
                                  size: 40, color: theme.colorScheme.primary),
                            ),
                          ]),
                        RichAttributionWidget(
                          showFlutterMapAttribution: false,
                          popupBackgroundColor: tokens.mapOverlaySurface,
                          attributions: <SourceAttribution>[
                            TextSourceAttribution(
                              AppConfig.tileAttribution,
                              textStyle: TextStyle(color: tokens.onMapOverlay),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Column(
                        children: <Widget>[
                          IconButton.filledTonal(
                            tooltip: l.sightingsZoomIn,
                            icon: const Icon(Icons.add),
                            onPressed: () => _zoom(1),
                          ),
                          IconButton.filledTonal(
                            tooltip: l.sightingsZoomOut,
                            icon: const Icon(Icons.remove),
                            onPressed: () => _zoom(-1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
