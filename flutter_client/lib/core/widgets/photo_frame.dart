import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_tokens.dart';

/// Photo of a case inside a rounded frame with a visible 1 px border.
///
/// The border is drawn above the image so a dark photo never blends into the
/// dark background. The photo itself is never dimmed or recolored. When
/// [photoUrl] is null, empty or fails to load, a themed placeholder with the
/// `portal-photo-placeholder` key is shown instead, showing [initial] when
/// given and a person icon otherwise.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    super.key,
    required this.photoUrl,
    this.aspectRatio = 4 / 3,
    this.fit = BoxFit.cover,
    this.initial,
    this.semanticLabel,
  });

  final String? photoUrl;

  /// Fixed width / height ratio of the frame.
  final double aspectRatio;

  /// How the photo is inscribed in the frame.
  final BoxFit fit;

  /// Name initial shown in the placeholder instead of the icon.
  final String? initial;

  /// Label announced for the placeholder. Defaults to `portalNoPhoto`.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<AppTokens>()!;
    final url = photoUrl;

    Widget placeholder() => _Placeholder(
      tokens: tokens,
      initial: initial,
      semanticLabel:
          semanticLabel ?? AppLocalizations.of(context)?.portalNoPhoto,
    );

    final Widget content = (url == null || url.isEmpty)
        ? placeholder()
        : Image.network(
            url,
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, _, _) => placeholder(),
          );

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: AppTokens.radius12,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            content,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppTokens.radius12,
                    border: Border.all(color: tokens.photoBorder),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.tokens,
    required this.initial,
    required this.semanticLabel,
  });

  final AppTokens tokens;
  final String? initial;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final foreground = tokens.photoPlaceholderForeground;
    final text = initial?.trim() ?? '';
    final Widget glyph = text.isEmpty
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Icon(Icons.person, size: 64, color: foreground),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text.characters.first.toUpperCase(),
              style: Theme.of(context).textTheme.displayMedium
                  ?.copyWith(color: foreground),
            ),
          );
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: ColoredBox(
        key: const Key('portal-photo-placeholder'),
        color: tokens.photoPlaceholderBackground,
        child: Center(child: glyph),
      ),
    );
  }
}
