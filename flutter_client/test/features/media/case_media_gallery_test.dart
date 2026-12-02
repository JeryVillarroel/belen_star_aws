import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/media/bloc/case_media_gallery_cubit.dart';
import 'package:belen_star/features/media/data/media_uploader.dart';
import 'package:belen_star/features/media/presentation/case_media_gallery.dart';
import 'package:belen_star/features/media/presentation/media_upload_section.dart';
import 'package:belen_star/l10n/app_localizations.dart';

class _MockUploader extends Mock implements MediaUploader {}

const String _case = 'case-1';
const CaseMediaItem _main = CaseMediaItem(key: 'cases/case-1/main/m.jpg', url: 'https://x/m.jpg');
const CaseMediaItem _s1 = CaseMediaItem(key: 'cases/case-1/secondary/a.jpg', url: 'https://x/a.jpg');
const CaseMediaItem _s2 = CaseMediaItem(key: 'cases/case-1/secondary/b.png', url: 'https://x/b.png');

Widget _host(CaseMediaGalleryCubit cubit) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider<CaseMediaGalleryCubit>.value(
          value: cubit,
          child: const SingleChildScrollView(
            child: Column(children: <Widget>[
              CaseMediaGallery(secondary: false),
              CaseMediaGallery(secondary: true),
            ]),
          ),
        ),
      ),
    );

void main() {
  late _MockUploader uploader;
  setUp(() {
    uploader = _MockUploader();
    when(() => uploader.listCaseMedia(_case)).thenAnswer((_) async =>
        const CaseMediaList(main: _main, secondary: <CaseMediaItem>[_s1, _s2]));
  });

  group('CaseMediaList.fromJson', () {
    test('parses main and secondary and skips malformed entries', () {
      final CaseMediaList m = CaseMediaList.fromJson(<String, dynamic>{
        'main': <String, dynamic>{'key': 'k', 'url': 'u'},
        'secondary': <dynamic>[
          <String, dynamic>{'key': 'k2', 'url': 'u2'},
          <String, dynamic>{'key': 3},
        ],
      });
      expect(m.main?.key, 'k');
      expect(m.secondary.map((CaseMediaItem i) => i.key), <String>['k2']);
    });
    test('null main and missing list give an empty result', () {
      final CaseMediaList m = CaseMediaList.fromJson(<String, dynamic>{'main': null});
      expect(m.main, isNull);
      expect(m.secondary, isEmpty);
    });
  });

  group('CaseMediaGalleryCubit', () {
    test('delete removes only the deleted secondary key', () async {
      when(() => uploader.deleteCaseMedia(_case, _s1.key)).thenAnswer((_) async {});
      final CaseMediaGalleryCubit c = CaseMediaGalleryCubit(uploader: uploader, caseId: _case);
      addTearDown(c.close);
      await c.load();
      await c.delete(_s1.key);
      expect(c.state.media.main?.key, _main.key);
      expect(c.state.media.secondary.map((CaseMediaItem i) => i.key), <String>[_s2.key]);
      expect(c.state.deleting, isEmpty);
      expect(c.state.deleteFailed, isFalse);
    });
    test('deleting the main photo clears it', () async {
      when(() => uploader.deleteCaseMedia(_case, _main.key)).thenAnswer((_) async {});
      final CaseMediaGalleryCubit c = CaseMediaGalleryCubit(uploader: uploader, caseId: _case);
      addTearDown(c.close);
      await c.load();
      await c.delete(_main.key);
      expect(c.state.media.main, isNull);
      expect(c.state.media.secondary.length, 2);
    });
    test('a failed delete keeps the photo and flags the error', () async {
      when(() => uploader.deleteCaseMedia(_case, _s2.key))
          .thenThrow(const UnknownFailure());
      final CaseMediaGalleryCubit c = CaseMediaGalleryCubit(uploader: uploader, caseId: _case);
      addTearDown(c.close);
      await c.load();
      await c.delete(_s2.key);
      expect(c.state.media.secondary.length, 2);
      expect(c.state.deleteFailed, isTrue);
    });
    test('a failed load ends in the error phase', () async {
      when(() => uploader.listCaseMedia(_case)).thenThrow(const UnknownFailure());
      final CaseMediaGalleryCubit c = CaseMediaGalleryCubit(uploader: uploader, caseId: _case);
      addTearDown(c.close);
      await c.load();
      expect(c.state.phase, GalleryPhase.error);
    });
  });

  testWidgets('shows saved photos and deletes one after confirmation',
      (WidgetTester tester) async {
    when(() => uploader.deleteCaseMedia(_case, _main.key)).thenAnswer((_) async {});
    final CaseMediaGalleryCubit c = CaseMediaGalleryCubit(uploader: uploader, caseId: _case);
    addTearDown(c.close);
    await c.load();
    await tester.pumpWidget(_host(c));
    await tester.pump();
    expect(find.byTooltip('Delete photo'), findsNWidgets(3));

    await tester.tap(find.byTooltip('Delete photo').first);
    await tester.pumpAndSettle();
    expect(find.text('Delete this photo?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => uploader.deleteCaseMedia(any(), any()));

    await tester.tap(find.byTooltip('Delete photo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete photo'));
    await tester.pumpAndSettle();
    verify(() => uploader.deleteCaseMedia(_case, _main.key)).called(1);
    expect(find.text('The case has no main photo.'), findsOneWidget);
    expect(find.byTooltip('Delete photo'), findsNWidgets(2));
  });

  group('detectImageMime', () {
    test('uses the file signature, not the extension', () {
      expect(detectImageMime('a.jpg', <int>[0xFF, 0xD8, 0xFF, 0xE0]), 'image/jpeg');
      expect(detectImageMime('a.jpg',
          <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), 'image/png');
      expect(detectImageMime('a.png', <int>[0xFF, 0xD8, 0xFF, 0xDB]), 'image/jpeg');
    });
    test('WebP or HEIC renamed to .jpg is not an accepted image type', () {
      // RIFF....WEBP
      expect(detectImageMime('a.jpg', 'RIFF\x00\x00\x00\x00WEBP'.codeUnits),
          'application/octet-stream');
      // ....ftypheic
      expect(detectImageMime('a.jpg', '\x00\x00\x00\x18ftypheic'.codeUnits),
          'application/octet-stream');
    });
    test('an empty file keeps the name-based type', () {
      expect(detectImageMime('a.jpg', <int>[]), 'image/jpeg');
    });
  });
}
