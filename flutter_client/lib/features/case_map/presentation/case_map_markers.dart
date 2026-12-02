import 'package:flutter/material.dart';

import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';

/// Smallest touch and focus target of a marker.
const double kMarkerMinTarget = 44;

/// Visual and interactive part of one Case_Map marker (Req 9.14, 9.15, 9.19,
/// 9.29). The Last_Seen marker is a pin, a Sighting_Marker is a circle in
/// Bright Golden Yellow. A likely match is larger, has an accent ring, and a
/// badge. The widget takes keyboard focus (Tab) and activates with Enter or
/// Space.
class MapMarkerButton extends StatefulWidget {
  const MapMarkerButton({
    super.key,
    required this.style,
    required this.semanticLabel,
    required this.onActivate,
    this.selected = false,
  });

  final MarkerStyle style;
  final String semanticLabel;
  final VoidCallback onActivate;
  final bool selected;

  @override
  State<MapMarkerButton> createState() => _MapMarkerButtonState();
}

class _MapMarkerButtonState extends State<MapMarkerButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = appTokensOf(context);
    final style = widget.style;
    final double box = style.size < kMarkerMinTarget
        ? kMarkerMinTarget
        : style.size;

    final Widget visual = style.isPin
        ? Icon(
            Icons.location_on,
            size: style.size,
            color: scheme.primary,
            shadows: [Shadow(blurRadius: 3, color: tokens.markerShadow)],
          )
        : _circle(scheme, tokens);

    final Widget focusRing = DecoratedBox(
      decoration: BoxDecoration(
        shape: style.isPin ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: style.isPin ? BorderRadius.circular(8) : null,
        border: Border.all(
          color: (_focused || widget.selected)
              ? scheme.onSurface
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: Padding(padding: const EdgeInsets.all(1), child: visual),
    );

    return Semantics(
      label: widget.semanticLabel,
      button: true,
      selected: widget.selected,
      focusable: true,
      onTap: widget.onActivate,
      excludeSemantics: true,
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onActivate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onActivate,
          child: SizedBox(
            width: box,
            height: box,
            child: Align(
              alignment: style.isPin ? Alignment.topCenter : Alignment.center,
              child: focusRing,
            ),
          ),
        ),
      ),
    );
  }

  Widget _circle(ColorScheme scheme, AppTokens tokens) {
    final style = widget.style;
    final fill = tokens.sightingMarkerFill;
    return SizedBox(
      width: style.size,
      height: style.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fill,
                border: Border.all(
                  color: style.accentRing ? scheme.secondary : tokens.markerInk,
                  width: style.accentRing ? 4 : 2,
                ),
              ),
              child: Center(
                child: style.orderNumber == null
                    ? null
                    : Text(
                        '${style.orderNumber}',
                        style: tokens.body.copyWith(
                          color: tokens.markerInk,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ),
          if (style.badge)
            Positioned(
              top: -6,
              right: -6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.secondary,
                  border: Border.all(color: tokens.markerBadgeBorder, width: 1),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.star, size: 12, color: scheme.onSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
