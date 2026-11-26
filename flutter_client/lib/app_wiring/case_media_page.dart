import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

/// Media step of a case: main photo and secondary photos (Req 12).
class CaseMediaPage extends StatelessWidget {
  const CaseMediaPage({super.key, required this.caseId});

  final String caseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final uploader = context.read<MediaUploader>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.mediaScreenTitle,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        Text(l10n.mediaMainPhoto,
            style: Theme.of(context).textTheme.titleMedium),
        BlocProvider(
          create: (_) => MediaUploadBloc(
              uploader: uploader, kind: MediaKind.caseMain, caseId: caseId),
          child: const MediaUploadSection(),
        ),
        const SizedBox(height: 24),
        Text(l10n.mediaSecondaryPhotos,
            style: Theme.of(context).textTheme.titleMedium),
        BlocProvider(
          create: (_) => MediaUploadBloc(
              uploader: uploader,
              kind: MediaKind.caseSecondary,
              caseId: caseId),
          child: const MediaUploadSection(),
        ),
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
