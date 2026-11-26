import 'package:flutter/material.dart';

import 'package:belen_star/core/widgets/case_carousel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Placeholder shown while the Home loads, with the carousel height.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final Color block = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Semantics(
      label: l10n.homeLoading,
      child: ExcludeSemantics(
        child: SizedBox(
          key: const Key('home-skeleton'),
          height: kPortalCarouselHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: ColoredBox(color: block, child: const SizedBox.expand())),
              const SizedBox(height: 12),
              FractionallySizedBox(
                widthFactor: 0.5,
                child: SizedBox(height: 20, child: ColoredBox(color: block)),
              ),
              const SizedBox(height: 8),
              FractionallySizedBox(
                widthFactor: 0.3,
                child: SizedBox(height: 20, child: ColoredBox(color: block)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
