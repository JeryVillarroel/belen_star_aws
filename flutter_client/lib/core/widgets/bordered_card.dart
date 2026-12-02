import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/tokens_fallback.dart';

/// Card with a 1 px hairline border, radius 12 and the level-1 elevation.
///
/// Colors come from the ambient [Theme] and [AppTokens]. Inner padding is
/// at least 16 px and directional, so it mirrors in RTL.
class BorderedCard extends StatelessWidget {
  const BorderedCard({
    super.key,
    required this.child,
    this.padding = AppTokens.padding16,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
    this.semanticLabel,
    this.borderColor,
    this.borderWidth = 1,
  });

  final Widget child;

  /// Inner padding. Defaults to 16 px on every side; callers should keep
  /// every side at 16 px or more.
  final EdgeInsetsGeometry padding;

  /// When non-null the whole card is tappable with ink feedback.
  final VoidCallback? onTap;

  final Clip clipBehavior;

  /// Optional label announced for the whole card.
  final String? semanticLabel;

  /// Overrides the hairline border color (for example an emphasis accent).
  final Color? borderColor;

  /// Border width in logical pixels.
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = appTokensOf(context);
    final content = Padding(padding: padding, child: child);

    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: AppTokens.radius12,
        border: Border.all(
          color: borderColor ?? tokens.hairlineBorder,
          width: borderWidth,
        ),
        boxShadow: tokens.elevation1,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: AppTokens.radius12,
        clipBehavior: clipBehavior,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                borderRadius: AppTokens.radius12,
                child: content,
              ),
      ),
    );

    if (semanticLabel == null) return card;
    return Semantics(container: true, label: semanticLabel, child: card);
  }
}
