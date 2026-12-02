import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/theme/photo_metrics.dart';
import 'package:belen_star/core/widgets/case_photo_box.dart';
import 'package:belen_star/core/widgets/photo_frame.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';
import 'package:belen_star/features/portal/presentation/portal_page.dart';
import 'package:belen_star/features/portal/presentation/portal_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_in_themes.dart';

class _Repo implements PortalRepository {
  _Repo(this.cases);
  final List<PublicCase> cases;

  @override
  Future<List<PublicCase>> fetch({
    double? lat,
    double? lon,
    required int limit,
    String? country,
  }) async => cases;
}

const String _url = 'https://example.invalid/photo.jpg';

PublicCase _case({String? photoUrl}) => PublicCase(
  caseId: 'c1',
  fullName: 'Maria Lopez',
  photoUrl: photoUrl,
  country: 'US',
);

Size _frameSize(WidgetTester t) => t.getSize(find.byType(PhotoFrame).first);

void main() {
  group('CasePhotoBox.heightFor', () {
    test('is min(width * 0.75, cap) on both sides of each cap', () {
      for (final double cap in <double>[
        kPortalPhotoMaxHeight,
        kPortalDetailPhotoMaxHeight,
      ]) {
        final double edge = cap / kPortalPhotoAspect;
        expect(CasePhotoBox.heightFor(edge - 40, cap), (edge - 40) * 0.75);
        expect(CasePhotoBox.heightFor(edge, cap), cap);
        expect(CasePhotoBox.heightFor(edge + 40, cap), cap);
      }
    });
  });

  group('CasePhotoBox layout', () {
    for (final ThemeCase theme in ThemeCase.values) {
      for (final double width in <double>[200, 300, 360, 480, 900]) {
        for (final double cap in <double>[
          kPortalPhotoMaxHeight,
          kPortalDetailPhotoMaxHeight,
        ]) {
          testWidgets(
            'width $width cap $cap keeps 4:3, centered (${theme.name})',
            (t) async {
              await pumpInTheme(
                t,
                Align(
                  alignment: Alignment.topLeft,
                  child: CasePhotoBox(
                    photoUrl: null,
                    width: width,
                    maxHeight: cap,
                  ),
                ),
                mode: theme.mode,
                size: Size(width + 40, 800),
              );
              expect(t.takeException(), isNull);
              final Size frame = _frameSize(t);
              expect(frame.width / frame.height, closeTo(4 / 3, 0.001));
              expect(frame.height, closeTo(CasePhotoBox.heightFor(width, cap), 0.001));
              final bool binds = width * 0.75 > cap;
              expect(
                frame.width,
                closeTo(binds ? cap / 0.75 : width, 0.001),
              );
              // Centered in the requested width.
              final double left = t.getTopLeft(find.byType(PhotoFrame)).dx;
              final double outerLeft = t.getTopLeft(find.byType(CasePhotoBox)).dx;
              expect(left - outerLeft, closeTo((width - frame.width) / 2, 0.001));
              expect(find.byKey(const Key('portal-photo-placeholder')), findsOneWidget);
            },
          );
        }
      }
    }

    for (final ThemeCase theme in ThemeCase.values) {
      testWidgets('uses BoxFit.contain for the image (${theme.name})', (t) async {
        await pumpInTheme(
          t,
          const CasePhotoBox(photoUrl: _url, width: 300),
          mode: theme.mode,
          settle: false,
        );
        expect(t.takeException(), isNull);
        final Finder image = find.byType(Image);
        expect(image, findsOneWidget);
        expect(t.widget<Image>(image).fit, BoxFit.contain);
      });
    }
  });

  group('PortalCaseDetailPage photo', () {
    Future<void> pumpDetail(
      WidgetTester t,
      ThemeCase theme,
      double width,
      PublicCase c, {
      required bool settle,
    }) async {
      final PortalBloc bloc = PortalBloc(repository: _Repo(<PublicCase>[c]));
      addTearDown(bloc.close);
      await pumpInTheme(
        t,
        PortalCaseDetailPage(caseId: c.caseId, hasSession: false),
        mode: theme.mode,
        size: Size(width, 1600),
        providers: <BlocProvider>[BlocProvider<PortalBloc>.value(value: bloc)],
        settle: false,
      );
      for (int i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      if (settle) await t.pumpAndSettle();
    }

    for (final ThemeCase theme in ThemeCase.values) {
      for (final double width in <double>[360, 480, 900, 1400]) {
        testWidgets('image is contain and frame is 4:3 at $width (${theme.name})',
            (t) async {
          await pumpDetail(t, theme, width, _case(photoUrl: _url), settle: false);
          expect(t.takeException(), isNull);
          final Finder image = find.byType(Image);
          if (image.evaluate().isNotEmpty) {
            expect(t.widget<Image>(image.first).fit, BoxFit.contain);
          }
          final Size frame = _frameSize(t);
          expect(frame.width / frame.height, closeTo(4 / 3, 0.001));
          expect(frame.height, lessThanOrEqualTo(kPortalDetailPhotoMaxHeight + 0.001));
          if (width >= 900) {
            expect(frame.height, closeTo(kPortalDetailPhotoMaxHeight, 0.001));
            expect(frame.width, closeTo(kPortalDetailPhotoMaxHeight / 0.75, 0.001));
          }
        });

        testWidgets('placeholder keeps 4:3 at $width (${theme.name})', (t) async {
          await pumpDetail(t, theme, width, _case(), settle: true);
          expect(t.takeException(), isNull);
          expect(find.byKey(const Key('portal-photo-placeholder')), findsOneWidget);
          final Size placeholder =
              t.getSize(find.byKey(const Key('portal-photo-placeholder')));
          expect(placeholder.width / placeholder.height, closeTo(4 / 3, 0.001));
        });
      }

      testWidgets('uses the same geometry as the carousel item (${theme.name})',
          (t) async {
        // Detail: ratio and contain.
        await pumpDetail(t, theme, 900, _case(), settle: true);
        final Size detail = _frameSize(t);

        // Carousel item at a width that makes its cap bind as well.
        await pumpInTheme(
          t,
          const Align(
            alignment: Alignment.topLeft,
            child: PortalCarouselItem(
              item: PublicCase(caseId: 'c1', fullName: 'Maria Lopez'),
              photoWidth: 600,
            ),
          ),
          mode: theme.mode,
          size: const Size(700, 800),
        );
        final Size item = _frameSize(t);
        expect(detail.width / detail.height, closeTo(item.width / item.height, 0.001));
        expect(item.height, closeTo(kPortalPhotoMaxHeight, 0.001));
        expect(detail.height, closeTo(kPortalDetailPhotoMaxHeight, 0.001));

        // Both go through CasePhotoBox with BoxFit.contain.
        expect(find.byType(CasePhotoBox), findsOneWidget);
        expect(t.widget<CasePhoto>(find.byType(CasePhoto)).fit, BoxFit.contain);
      });
    }
  });
}
