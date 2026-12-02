import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/home/presentation/home_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_in_themes.dart';

final DateTime _seen = DateTime.utc(2024, 5, 3, 14, 30);

PublicCase _public({String? address = 'Calle Falsa 123', int? age = 34}) =>
    PublicCase(
      caseId: 'c1',
      fullName: 'Maria Lopez',
      age: age,
      gender: 'F',
      lastSeenAddress: address,
      status: 'ACTIVO',
      lastSeenAt: _seen,
    );

void main() {
  group('HomeCardItem', () {
    test('fromPublic copies age, last seen time and address', () {
      final i = HomeCardItem.fromPublic(_public());
      expect(i.age, 34);
      expect(i.lastSeenAt, _seen);
      expect(i.lastSeenAddress, 'Calle Falsa 123');
      expect(i.isPublicReadOnly, isTrue);
    });

    test('facts are part of equality', () {
      expect(
        HomeCardItem.fromPublic(_public()),
        isNot(HomeCardItem.fromPublic(_public(age: 35))),
      );
    });
  });

  // Requirement 20.12 replaces the Requirement 1.8 card (photo, name and
  // status only): the card now also shows age, last seen time and address.
  for (final scale in <double>[1.0, 2.0]) {
    testInBothThemes(
      'HomeCard shows facts under the photo without overflow (scale $scale)',
      () => SizedBox(
        width: 280,
        height: 480,
        child: HomeCard(
          item: HomeCardItem(
            caseId: 'c1',
            fullName: 'Maria Lopez',
            status: 'ACTIVO',
            age: 34,
            lastSeenAt: _seen,
            lastSeenAddress: 'Calle Falsa 123',
          ),
          mode: HomeMode.reporter,
          onReportSighting: () {},
        ),
      ),
      textScale: scale,
      verify: (tester, theme) async {
        expect(find.text('Maria Lopez'), findsOneWidget);
        expect(find.text('34 años'), findsOneWidget);
        expect(find.textContaining('Calle Falsa 123'), findsOneWidget);
        expect(find.byKey(const Key('home-status-c1')), findsOneWidget);
        expect(
          find.byKey(const Key('home-report-sighting-c1')),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('HomeCard omits a missing address and age', (tester) async {
    await pumpInTheme(
      tester,
      HomeCard(
        item: HomeCardItem.fromPublic(_public(address: ' ', age: null)),
        mode: HomeMode.none,
      ),
      mode: ThemeMode.light,
    );
    expect(find.textContaining('Calle'), findsNothing);
    expect(find.textContaining('años'), findsNothing);
    expect(find.byKey(const Key('home-status-c1')), findsOneWidget);
  });
}
