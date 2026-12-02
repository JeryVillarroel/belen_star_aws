import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/core/widgets/case_carousel.dart';
import 'package:belen_star/core/widgets/case_photo_box.dart';
import 'package:belen_star/core/widgets/status_badge.dart';
import 'package:belen_star/core/util/geo.dart';
import 'package:belen_star/core/util/time_format.dart';
import 'package:belen_star/l10n/app_localizations.dart';

export 'package:belen_star/core/theme/photo_metrics.dart';
export 'package:belen_star/core/widgets/case_photo_box.dart'
    show CasePhoto, CasePhotoBox;
export 'package:belen_star/core/widgets/case_carousel.dart'
    show
        kPortalAutoAdvanceInterval,
        kPortalCarouselHeight,
        portalCarouselExtents;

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

/// Summary lines shared by cards and the detail view.
class CaseFacts extends StatelessWidget {
  const CaseFacts({super.key, required this.item, required this.showDistance});

  final PublicCase item;
  final bool showDistance;

  @override
  Widget build(BuildContext context) {
    return CaseFactsView(
      fullName: item.fullName,
      age: item.age,
      lastSeenAt: item.lastSeenAt,
      lastSeenAddress: item.lastSeenAddress,
      status: item.status,
      distanceKm: showDistance ? item.distanceKm : null,
    );
  }
}

/// Name, age, last-seen time, last-seen address, optional distance and status
/// badge of a case, built from primitive values so the Portal and the Home
/// cards show the same facts (Req 20.8). Null or blank fields are omitted
/// without leaving a gap.
class CaseFactsView extends StatelessWidget {
  const CaseFactsView({
    super.key,
    required this.fullName,
    this.age,
    this.lastSeenAt,
    this.lastSeenAddress,
    this.status,
    this.distanceKm,
    this.statusKey,
    this.extraBadges = const <Widget>[],
  });

  final String fullName;
  final int? age;
  final DateTime? lastSeenAt;
  final String? lastSeenAddress;
  final String? status;

  /// Shown only when not null.
  final double? distanceKm;

  /// Key given to the status badge (or its text fallback).
  final Key? statusKey;

  /// Widgets shown next to the status badge.
  final List<Widget> extraBadges;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    final TextTheme text = theme.textTheme;
    final TextStyle? secondary = text.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final DateTime? seen = lastSeenAt;
    final double? km = distanceKm;
    final String address = (lastSeenAddress ?? '').trim();
    final CaseStatus? parsed = CaseStatus.tryParse(status);
    final Widget? badge = parsed != null
        ? StatusBadge(key: statusKey, status: parsed)
        : status != null
        ? Text(
            portalStatusLabel(l10n, status),
            key: statusKey,
            style: secondary,
          )
        : null;
    return EnsureAppTokens(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(fullName, style: text.titleMedium),
          if (age != null) Text(l10n.portalAgeYears(age!), style: secondary),
          if (seen != null)
            Tooltip(
              message: utcIsoString(seen),
              child: Text(
                l10n.portalLastSeenOn(formatLocalTime(seen)),
                style: secondary,
              ),
            ),
          if (address.isNotEmpty)
            Text(l10n.portalLastSeenAt(address), style: secondary),
          if (km != null)
            Text(
              l10n.portalDistanceAway(formatDistanceKmLabel(km)),
              style: secondary,
            ),
          const SizedBox(height: AppTokens.space8),
          if (badge != null || extraBadges.isNotEmpty)
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space4,
              children: <Widget>[?badge, ...extraBadges],
            ),
        ],
      ),
    );
  }
}

/// Fallback photo width when none is supplied.
const double kPortalDefaultPhotoWidth = 280;

/// Space taken around the photo by the card: 4 px outer margin and 16 px
/// inner padding on each side.
const double kPortalCardInset = 2 * (AppTokens.space4 + AppTokens.space16);

/// One item of the Portal carousel: a bordered card with the photo and the
/// case facts (Req 2.1-2.8, 8.2, 9.3).
///
/// The content sits in a non-interactive scroll view so a bounded item height
/// (shrunken carousel extent, larger text scale) never raises a layout overflow.
class PortalCarouselItem extends StatelessWidget {
  const PortalCarouselItem({
    super.key,
    required this.item,
    this.photoWidth = kPortalDefaultPhotoWidth,
  });

  final PublicCase item;

  /// Width of the carousel item, equal for every item regardless of shrink state.
  final double photoWidth;

  @override
  Widget build(BuildContext context) {
    final double inner = math.max(0, photoWidth - kPortalCardInset);
    final String name = item.fullName.trim();
    return EnsureAppTokens(
      child: Semantics(
        label: item.fullName,
        button: true,
        excludeSemantics: true,
        child: Padding(
          padding: AppTokens.padding4,
          child: BorderedCard(
            child: ClipRect(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    CasePhotoBox(
                      photoUrl: item.photoUrl,
                      width: inner,
                      initial: name.isEmpty ? null : name,
                    ),
                    const SizedBox(height: AppTokens.space12),
                    CaseFacts(item: item, showDistance: false),
                  ],
                ),
              ),
            ),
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
  const PortalCarouselView({
    super.key,
    required this.cases,
    required this.onSelect,
  });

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
      itemBuilder: (BuildContext context, PublicCase c, double photoWidth) =>
          PortalCarouselItem(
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
  const CountryFilter({
    super.key,
    required this.value,
    required this.onChanged,
  });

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
        iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(labelText: l10n.portalCountryLabel),
        items: <DropdownMenuItem<String>>[
          for (final CountryOption o in countryOptions)
            DropdownMenuItem<String>(
              value: o.code,
              child: Text(o.nameOf(l10n)),
            ),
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
