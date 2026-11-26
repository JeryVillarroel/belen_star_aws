import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/l10n/app_localizations.dart';

String? _mimeFromName(String name) {
  final String n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.png')) return 'image/png';
  return null;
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
  return <PickedMedia>[
    for (final PlatformFile f in picked)
      PickedMedia(
        name: f.name,
        mimeType: _mimeFromName(f.name) ?? 'application/octet-stream',
        bytes: await f.readAsBytes(),
      ),
  ];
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final UploadItem i in s.items) _Preview(item: i),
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

class _Preview extends StatelessWidget {
  const _Preview({required this.item});
  final UploadItem item;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context)!;
    return SizedBox(
      width: 120,
      child: Column(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(item.file.bytes,
                width: 120,
                height: 120,
                fit: BoxFit.cover,
                semanticLabel: item.file.name,
                errorBuilder: (_, _, _) =>
                    const SizedBox(width: 120, height: 120)),
          ),
          Text(item.file.name,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          if (item.status != UploadItemStatus.pending) ...<Widget>[
            LinearProgressIndicator(value: item.percent / 100),
            Text(l.mediaProgress(item.percent)),
          ],
        ],
      ),
    );
  }
}
