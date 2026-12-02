import 'package:file_picker/file_picker.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/theme/app_tokens.dart';
import 'package:belen_star/core/theme/tokens_fallback.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/core/widgets/bordered_card.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/l10n/app_localizations.dart';

String? _mimeFromName(String name) {
  final String n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.png')) return 'image/png';
  return null;
}

/// Image type from the file signature, or null for anything that is not
/// JPEG or PNG.
String? mimeFromBytes(List<int> b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  const List<int> png = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (b.length >= png.length) {
    for (int i = 0; i < png.length; i++) {
      if (b[i] != png[i]) return null;
    }
    return 'image/png';
  }
  return null;
}

/// Type of a picked file. The content decides: a WebP, HEIC or AVIF file
/// renamed to `.jpg` is rejected as an invalid type instead of being
/// accepted and failing later. Empty files keep the name-based type so the
/// validator reports them as empty.
String detectImageMime(String name, List<int> bytes) {
  if (bytes.isEmpty) return _mimeFromName(name) ?? 'application/octet-stream';
  return mimeFromBytes(bytes) ?? 'application/octet-stream';
}

/// Picks images with `file_picker`. Files with other extensions are still
/// returned (with a non-image type) so the validator can name them.
Future<List<PickedMedia>> pickImages({required bool multiple}) async {
  final List<PlatformFile> picked;
  if (multiple) {
    picked = await FilePicker.pickFiles();
  } else {
    final PlatformFile? f = await FilePicker.pickFile();
    picked = f == null ? const <PlatformFile>[] : <PlatformFile>[f];
  }
  final List<PickedMedia> out = <PickedMedia>[];
  for (final PlatformFile f in picked) {
    final Uint8List bytes = await f.readAsBytes();
    out.add(PickedMedia(
      name: f.name,
      mimeType: detectImageMime(f.name, bytes),
      bytes: bytes,
    ));
  }
  return out;
}
/// Selection, previews, progress, and upload actions bound to a
/// [MediaUploadBloc] found in the widget tree.
class MediaUploadSection extends StatelessWidget {
  const MediaUploadSection({super.key, this.picker = pickImages});

  /// Injectable for tests.
  final Future<List<PickedMedia>> Function({required bool multiple}) picker;

  String _errorText(AppLocalizations l, String name, String code) =>
      switch (code) {
        ValidationCode.invalidType => l.mediaErrorInvalidType(name),
        ValidationCode.fileEmpty => l.mediaErrorEmpty(name),
        ValidationCode.fileTooLarge => l.mediaErrorTooLarge(name),
        ValidationCode.tooMany => l.mediaErrorTooMany,
        _ => l.mediaUploadFailed,
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final MediaUploadBloc bloc = context.read<MediaUploadBloc>();
    final bool multiple = bloc.kind != MediaKind.caseMain;
    return BlocBuilder<MediaUploadBloc, MediaUploadState>(
      builder: (BuildContext context, MediaUploadState s) {
        final bool busy = s.phase == MediaPhase.uploading ||
            s.phase == MediaPhase.confirming;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            OutlinedButton.icon(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(multiple ? l.mediaSelectFiles : l.mediaSelectMain),
              onPressed: busy
                  ? null
                  : () async {
                      final List<PickedMedia> files =
                          await picker(multiple: multiple);
                      if (files.isNotEmpty) bloc.add(FilesSelected(files));
                    },
            ),
            for (final e in s.errors)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_errorText(l, e.fileName, e.code),
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final UploadItem i in s.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _Preview(item: i),
                  ),
              ],
            ),
            if (s.noFaceDetected)
              Text(l.mediaNoFaceDetected,
                  style: TextStyle(color: Theme.of(context).colorScheme.error))
            else if (s.phase == MediaPhase.failed)
              Text(l.mediaUploadFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (s.phase == MediaPhase.done) Text(l.mediaUploadDone),
            const SizedBox(height: 8),
            if (s.phase == MediaPhase.failed && !s.noFaceDetected)
              FilledButton(
                  onPressed: () => bloc.add(const Retry()),
                  child: Text(l.mediaRetry))
            else
              FilledButton(
                onPressed: busy ||
                        s.items.isEmpty ||
                        s.phase == MediaPhase.done ||
                        s.noFaceDetected
                    ? null
                    : () => bloc.add(const UploadStarted()),
                child: Text(l.mediaUpload),
              ),
          ],
        );
      },
    );
  }
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _Preview extends StatelessWidget {
  const _Preview({required this.item});
  final UploadItem item;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    final ThemeData theme = Theme.of(context);
    final AppTokens tokens = appTokensOf(context);
    final bool failed = item.status == UploadItemStatus.failed;
    final bool uploaded = item.status == UploadItemStatus.uploaded;
    final IconData statusIcon = failed
        ? Icons.error_outline
        : uploaded
            ? Icons.check_circle_outline
            : Icons.cloud_upload_outlined;
    final Color statusColor =
        failed ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;
    final Widget placeholder = ColoredBox(
      color: tokens.photoPlaceholderBackground,
      child: Icon(Icons.image_outlined, color: tokens.photoPlaceholderForeground),
    );
    return BorderedCard(
      padding: AppTokens.padding16,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 72,
            height: 72,
            child: ClipRRect(
              borderRadius: AppTokens.radius12,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Image.memory(item.file.bytes,
                      fit: BoxFit.cover,
                      semanticLabel: item.file.name,
                      errorBuilder: (_, _, _) => placeholder),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: AppTokens.radius12,
                        border: Border.all(color: tokens.photoBorder),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
                Text(_formatSize(item.file.bytes.length),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                if (item.status != UploadItemStatus.pending) ...<Widget>[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: item.percent / 100,
                    color: failed
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Icon(statusIcon, size: 16, color: statusColor),
                      const SizedBox(width: 4),
                      Text(l.mediaProgress(item.percent),
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: statusColor)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}