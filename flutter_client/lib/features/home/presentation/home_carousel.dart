import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/core/widgets/case_carousel.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/home/presentation/home_card.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Carousel of Home cards built on the shared [CaseCarousel].
///
/// A tap opens the case detail, or the public detail for read-only public
/// items. The report button opens the new-sighting form.
class HomeCarousel extends StatelessWidget {
  const HomeCarousel({super.key, required this.items, required this.mode});

  final List<HomeCardItem> items;
  final HomeMode mode;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return CaseCarousel<HomeCardItem>(
      carouselKey: const Key('home-carousel'),
      items: items,
      // The report-sighting button must receive taps (reporter cards).
      enableSplash: mode != HomeMode.reporter,
      semanticLabel: l10n.homeCarouselLabel,
      onSelect: (HomeCardItem i) => context.go(
        (i.isPublicReadOnly
                ? AppRoute.publicCase(i.caseId)
                : AppRoute.caseDetail(i.caseId))
            .location,
      ),
      itemBuilder: (BuildContext context, HomeCardItem i, double photoWidth) =>
          HomeCard(
            key: ValueKey<String>(i.caseId),
            item: i,
            mode: mode,
            photoWidth: photoWidth,
            onReportSighting: () =>
                context.go(AppRoute.sightingNew(i.caseId).location),
          ),
    );
  }
}
