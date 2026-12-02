import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/features/media/bloc/case_media_gallery_cubit.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Saved photos of a case (main and additional) with a delete action each.
/// Reads a [CaseMediaGalleryCubit] from the tree.
class CaseMediaGallery extends StatelessWidget {
  const CaseMediaGallery({super.key, required this.secondary});

  /// true shows the additional photos; false shows the main photo.
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    return BlocBuilder<CaseMediaGalleryCubit, CaseMediaGalleryState>(
      builder: (BuildContext context, CaseMediaGalleryState s) {
        if (s.phase == GalleryPhase.loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          );
        }
        if (s.phase == GalleryPhase.error) {
          return Row(
            children: <Widget>[
              Expanded(
                child: Text(l.mediaLoadFailed,
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
              TextButton(
                onPressed: () => context.read<CaseMediaGalleryCubit>().load(),
                child: Text(l.actionRetry),
              ),
            ],
          );
        }
        final List<CaseMediaItem> items = secondary
            ? s.media.secondary
            : <CaseMediaItem>[?s.media.main];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (items.isEmpty)
              Text(secondary ? l.mediaNoSecondaryPhotos : l.mediaNoMainPhoto,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant))
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  for (final CaseMediaItem i in items)
                    _SavedPhoto(
                      item: i,
                      main: !secondary,
                      deleting: s.deleting.contains(i.key),
                    ),
                ],
              ),
            if (s.deleteFailed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l.mediaDeleteFailed,
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
          ],
        );
      },
    );
  }
}

class _SavedPhoto extends StatelessWidget {
  const _SavedPhoto(
      {required this.item, required this.main, required this.deleting});
  final CaseMediaItem item;
  final bool main;
  final bool deleting;

  Future<void> _confirmDelete(BuildContext context) async {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final CaseMediaGalleryCubit cubit = context.read<CaseMediaGalleryCubit>();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(l.mediaDeleteConfirmTitle),
        content:
            Text(main ? l.mediaDeleteMainConfirmBody : l.mediaDeleteConfirmBody),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(l.actionCancel)),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(c).colorScheme.error,
                foregroundColor: Theme.of(c).colorScheme.onError),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(l.mediaDelete),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.delete(item.key);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    final AppTokens tokens = appTokensOf(context);
    final double size = main ? 160 : 120;
    final Widget placeholder = ColoredBox(
      color: tokens.photoPlaceholderBackground,
      child: Icon(Icons.image_outlined, color: tokens.photoPlaceholderForeground),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: AppTokens.radius12,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Image.network(item.url,
                fit: BoxFit.cover,
                semanticLabel: main ? l.mediaMainPhoto : l.mediaSecondaryPhotos,
                errorBuilder: (_, _, _) => placeholder),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: AppTokens.radius12,
                  border: Border.all(color: tokens.photoBorder),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: deleting
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 3)),
                    )
                  : IconButton.filled(
                      tooltip: l.mediaDelete,
                      style: IconButton.styleFrom(
                          backgroundColor: theme.colorScheme.errorContainer,
                          foregroundColor: theme.colorScheme.onErrorContainer),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmDelete(context),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
