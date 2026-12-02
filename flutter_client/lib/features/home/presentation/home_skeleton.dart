import 'package:flutter/material.dart';

import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/widgets/app_skeleton.dart';
import 'package:belen_star/core/widgets/case_carousel.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Placeholder shown while the Home loads, with the carousel height.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.homeLoading,
      child: const ExcludeSemantics(
        child: SizedBox(
          key: Key('home-skeleton'),
          height: kPortalCarouselHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: AppSkeletonBox(
                  width: double.infinity,
                  height: double.infinity,
                  borderRadius: AppTokens.radius12,
                ),
              ),
              SizedBox(height: AppTokens.space12),
              FractionallySizedBox(
                widthFactor: 0.5,
                child: AppSkeletonBox(height: 20),
              ),
              SizedBox(height: AppTokens.space8),
              FractionallySizedBox(
                widthFactor: 0.3,
                child: AppSkeletonBox(height: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
