import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/media/bloc/case_media_gallery_cubit.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/case_media_gallery.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Media step of a case: saved photos with delete, plus upload of the main
/// photo and secondary photos (Req 12).
class CaseMediaPage extends StatelessWidget {
  const CaseMediaPage({super.key, required this.caseId});
  final String caseId;

  @override
  Widget build(BuildContext context) {
    final uploader = context.read<MediaUploader>();
    return BlocProvider(
      create: (_) =>
          CaseMediaGalleryCubit(uploader: uploader, caseId: caseId)..load(),
      child: _CaseMediaView(caseId: caseId, uploader: uploader),
    );
  }
}

class _CaseMediaView extends StatelessWidget {
  const _CaseMediaView({required this.caseId, required this.uploader});
  final String caseId;
  final MediaUploader uploader;

  /// Upload section that reloads the saved photos once its upload is done.
  Widget _upload(BuildContext context, MediaKind kind) => BlocProvider(
        create: (_) =>
            MediaUploadBloc(uploader: uploader, kind: kind, caseId: caseId),
        child: BlocListener<MediaUploadBloc, MediaUploadState>(
          listenWhen: (MediaUploadState a, MediaUploadState b) =>
              a.phase != b.phase && b.phase == MediaPhase.done,
          listener: (BuildContext c, _) =>
              c.read<CaseMediaGalleryCubit>().load(),
          child: const MediaUploadSection(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final TextTheme text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.mediaScreenTitle, style: text.headlineSmall),
        const SizedBox(height: 16),
        Text(l10n.mediaMainPhoto, style: text.titleMedium),
        const SizedBox(height: 8),
        const CaseMediaGallery(secondary: false),
        const SizedBox(height: 12),
        _upload(context, MediaKind.caseMain),
        const SizedBox(height: 24),
        Text(l10n.mediaSecondaryPhotos, style: text.titleMedium),
        const SizedBox(height: 8),
        const CaseMediaGallery(secondary: true),
        const SizedBox(height: 12),
        _upload(context, MediaKind.caseSecondary),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go(AppRoute.caseDetail(caseId).location),
            icon: const Icon(Icons.arrow_back),
            label: Text(l10n.mapFollowUpBack),
          ),
        ),
      ],
    );
  }
}
