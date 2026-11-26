import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/widgets/case_carousel.dart';
import 'package:belen_star/core/util/geo.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/l10n/app_localizations.dart';

export 'package:belen_star/core/widgets/case_carousel.dart'
    show kPortalAutoAdvanceInterval, kPortalCarouselHeight, portalCarouselExtents;

String portalStatusLabel(AppLocalizations l10n, String? status) {
  switch (status) {
    case 'ACTIVO':
      return l10n.portalStatusActivo;
    case 'EN_INVESTIGACION':
      return l10n.portalStatusEnInvestigacion;
    case 'ENCONTRADO':
      return l10n.portalStatusEncontrado;
    case 'CERRADO':
      return l10n.portalStatusCerrado;
  }
  return status ?? '';
}

/// Photo of a case, or a placeholder when the URL is null or fails (Req 8.6).
class CasePhoto extends StatelessWidget {
  const CasePhoto({
    super.key,
    required this.photoUrl,
    this.height = 160,
    this.fit = BoxFit.cover,
    this.backgroundColor,
  });

  final String? photoUrl;
  final double height;

  /// How the photo is inscribed in its box.
  final BoxFit fit;

  /// Background behind the photo and placeholder. Defaults to
  /// `ColorScheme.surfaceContainerHighest`.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color background = backgroundColor ?? scheme.surfaceContainerHighest;
    Widget placeholder() => Semantics(
          label: l10n.portalNoPhoto,
          image: true,
          child: Container(
            key: const Key('portal-photo-placeholder'),
            height: height,
            width: double.infinity,
            color: background,
            child: Icon(Icons.person, size: 64, color: scheme.onSurfaceVariant),
          ),
        );
    final String? url = photoUrl;
    if (url == null || url.isEmpty) return placeholder();
    return ColoredBox(
      color: background,
      child: Image.network(
        url,
        height: height,
        width: double.infinity,
        fit: fit,
        errorBuilder: (_, _, _) => placeholder(),
      ),
    );
  }
}

/// Summary lines shared by cards and the detail view.
class CaseFacts extends StatelessWidget {
  const CaseFacts({super.key, required this.item, required this.showDistance});

  final PublicCase item;
  final bool showDistance;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final TextTheme text = Theme.of(context).textTheme;
    final DateTime? seen = item.lastSeenAt;
    final double? km = item.distanceKm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(item.fullName, style: text.titleMedium),
        if (item.age != null) Text(l10n.portalAgeYears(item.age!)),
        if (seen != null)
          Tooltip(
            message: utcIsoString(seen),
            child: Text(l10n.portalLastSeenOn(formatLocalTime(seen))),
          ),
        if ((item.lastSeenAddress ?? '').isNotEmpty)
          Text(l10n.portalLastSeenAt(item.lastSeenAddress!)),
        if (showDistance && km != null) Text(l10n.portalDistanceAway(formatDistanceKmLabel(km))),
        const SizedBox(height: 4),
        Chip(label: Text(portalStatusLabel(l10n, item.status)), visualDensity: VisualDensity.compact),
      ],
    );
  }
}

/// Fallback photo width when none is supplied.
const double kPortalDefaultPhotoWidth = 280;

/// Photo box height as a fraction of its width (same for every item).
const double kPortalPhotoAspect = 0.75;

/// Upper bound of the photo box height so the case facts below stay visible
/// inside the fixed carousel height (the photo is inscribed with BoxFit.contain).
const double kPortalPhotoMaxHeight = 200;

/// One item of the Portal carousel: photo plus case facts (Req 2.1-2.8, 8.2, 9.3).
///
/// The content sits in a non-interactive scroll view so a bounded item height
/// (shrunken carousel extent, larger text scale) never raises a layout overflow.
class PortalCarouselItem extends StatelessWidget {
  const PortalCarouselItem({super.key, required this.item, this.photoWidth = kPortalDefaultPhotoWidth});

  final PublicCase item;

  /// Width of the photo box, equal for every item regardless of shrink state.
  final double photoWidth;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: item.fullName,
      button: true,
      excludeSemantics: true,
      child: ClipRect(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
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
                padding: const EdgeInsets.all(12),
                child: CaseFacts(item: item, showDistance: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal Material 3 carousel with one item per case, in API order
/// (Req 1.1-1.6, 3.1-3.9, 4.1, 4.3, 8.1, 8.3-8.5, 9.1-9.4).
///
/// Thin wrapper over [CaseCarousel]; Auto_Advance and its pause rules live there.
class PortalCarouselView extends StatelessWidget {
  const PortalCarouselView({super.key, required this.cases, required this.onSelect});

  final List<PublicCase> cases;
  final ValueChanged<PublicCase> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return CaseCarousel<PublicCase>(
      carouselKey: const Key('portal-carousel'),
      items: cases,
      semanticLabel: l10n.portalCarouselLabel,
      onSelect: onSelect,
      itemBuilder: (BuildContext context, PublicCase c, double photoWidth) => PortalCarouselItem(
        key: ValueKey<String>(c.caseId),
        item: c,
        photoWidth: photoWidth,
      ),
    );
  }
}

/// Country combo box shown above the carousel. Keyboard operation (open with
/// Enter/Space/arrows, select with Enter) and the focus highlight come from
/// the Material dropdown.
class CountryFilter extends StatelessWidget {
  const CountryFilter({super.key, required this.value, required this.onChanged});

  /// Selected_Country code.
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final bool known = countryOptions.any((o) => o.code == value);
    return Semantics(
      label: l10n.portalCountryLabel,
      container: true,
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('portal-country-filter-$value'),
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(labelText: l10n.portalCountryLabel),
        items: <DropdownMenuItem<String>>[
          for (final CountryOption o in countryOptions)
            DropdownMenuItem<String>(value: o.code, child: Text(o.nameOf(l10n))),
          if (!known)
            DropdownMenuItem<String>(
              value: value,
              child: Text(countryDisplayName(l10n, value)),
            ),
        ],
        onChanged: (String? v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
