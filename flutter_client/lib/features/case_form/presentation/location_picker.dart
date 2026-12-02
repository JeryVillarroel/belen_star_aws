import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:belen_star/core/config/app_config.dart';
import 'package:belen_star/core/config/tile_url.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Default map center when no coordinate is set yet (Bethlehem).
const LatLng kDefaultPickerCenter = LatLng(31.7054, 35.2024);

/// Interactive map where a tap picks a location (Req 10.9). Typed
/// coordinates are handled by the form fields; pass the parsed value as
/// [selected] so the marker follows them. Uses the tile template of the active
/// theme brightness and always shows the attribution.
class LocationPicker extends StatelessWidget {
  const LocationPicker({
    super.key,
    required this.selected,
    required this.onPicked,
    this.height = 280,
    this.center,
  });

  final LatLng? selected;
  final ValueChanged<LatLng> onPicked;
  final double height;
  final LatLng? center;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final tokens = appTokensOf(context);
    final sel = selected;
    return Semantics(
      label: l10n.caseFormMapLabel,
      child: SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: FlutterMap(
            key: const Key('case-form-map'),
            options: MapOptions(
              initialCenter: sel ?? center ?? kDefaultPickerCenter,
              initialZoom: sel == null ? 3 : 13,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onTap: (_, point) => onPicked(point),
            ),
            children: [
              TileLayer(
                urlTemplate: tileUrlFor(theme.brightness),
                subdomains: const ['a', 'b', 'c', 'd'],
                userAgentPackageName: 'belen_star',
              ),
              if (sel != null)
                MarkerLayer(markers: [
                  Marker(
                    point: sel,
                    width: 40,
                    height: 40,
                    alignment: Alignment.topCenter,
                    child: Icon(Icons.location_on,
                        size: 40, color: theme.colorScheme.error),
                  ),
                ]),
              Align(
                alignment: Alignment.bottomRight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.mapOverlaySurface,
                    border: Border.all(color: tokens.mapOverlayBorder),
                    borderRadius: const BorderRadiusDirectional.only(
                      topStart: Radius.circular(8),
                    ),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      AppConfig.tileAttribution,
                      key: const Key('picker-attribution-text'),
                      softWrap: true,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: tokens.onMapOverlay,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
