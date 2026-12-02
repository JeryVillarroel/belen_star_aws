import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// Accessible label of the logo image: the localized application name.
String logoSemanticLabel(AppLocalizations l10n) => l10n.appName;

/// Theme-dependent logo with the localized application name beside it
/// (Req 21.9, 21.13).
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.height = 40,
    this.showName = true,
    this.onNavSurface = false,
  });

  final double height;
  final bool showName;

  /// True when drawn on the navigation surface: the name uses the nav
  /// foreground token and, when the theme defines a plate color, the mark
  /// sits on a light rounded plate (Req 20.6).
  final bool onNavSurface;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final tokens = theme.extension<AppTokens>();
    final plate = onNavSurface ? tokens?.navLogoPlate : null;
    final nameColor = onNavSurface ? tokens?.onNavSurface : null;
    final label = logoSemanticLabel(l10n);
    Widget logoRow(double size, bool nameFits) {
      Widget mark = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          AppTheme.logoAsset(brightness),
          height: size,
          width: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox(height: size, width: size),
        ),
      );
      if (plate != null) {
        mark = DecoratedBox(
          decoration: BoxDecoration(
            color: plate,
            borderRadius: AppTokens.radius12,
          ),
          child: Padding(padding: AppTokens.padding4, child: mark),
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: label,
            image: true,
            child: ExcludeSemantics(child: mark),
          ),
          if (nameFits) ...[
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                l10n.appName,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(color: nameColor),
              ),
            ),
          ],
        ],
      );
    }

    // The mark alone has a fixed size, so it stays usable inside intrinsic
    // layouts (navigation rail). With the name, shrink the mark and drop the
    // name when the slot is too narrow (compact app bar with large text).
    if (!showName) return logoRow(height, false);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final size = available < height ? available : height;
        return logoRow(size, available >= height + 12 + 24);
      },
    );
  }
}
