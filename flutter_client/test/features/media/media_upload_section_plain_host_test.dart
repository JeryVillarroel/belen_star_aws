import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _MockUploader extends Mock implements MediaUploader {}

/// Bug condition exploration (sighting-image-upload-fix, task 1, root cause 3).
/// Pumps the section under a plain MaterialApp (no AppTokens extension).
void main() {
  testWidgets('previews render after FilesSelected under a plain MaterialApp',
      (WidgetTester tester) async {
    final MediaUploadBloc bloc = MediaUploadBloc(
        uploader: _MockUploader(), kind: MediaKind.sighting);
    addTearDown(bloc.close);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider<MediaUploadBloc>.value(
          value: bloc,
          child: const SingleChildScrollView(child: MediaUploadSection()),
        ),
      ),
    ));

    bloc.add(FilesSelected(<PickedMedia>[
      PickedMedia(
          name: 'a.png', mimeType: 'image/png', bytes: Uint8List(10)),
    ]));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('a.png'), findsOneWidget);
  });
}
