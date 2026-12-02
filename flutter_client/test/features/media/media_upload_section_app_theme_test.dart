import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:belen_star/core/theme/app_theme.dart';
import 'package:belen_star/features/media/bloc/media_upload_bloc.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _MockUploader extends Mock implements MediaUploader {}

/// sighting-image-upload-fix: previews render under the app theme.
void main() {
  for (final ThemeData theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
    testWidgets('previews render under app theme (${theme.brightness.name})',
        (WidgetTester tester) async {
      final MediaUploadBloc bloc = MediaUploadBloc(
          uploader: _MockUploader(), kind: MediaKind.sighting);
      addTearDown(bloc.close);

      await tester.pumpWidget(MaterialApp(
        theme: theme,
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
        PickedMedia(name: 'a.png', mimeType: 'image/png', bytes: Uint8List(10)),
      ]));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('a.png'), findsOneWidget);
    });
  }
}
