import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/sightings/bloc/sighting_form_bloc.dart';
import 'package:belen_star/features/sightings/bloc/sighting_list_bloc.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';

class _FakeRepo implements SightingsRepository {
  int creates = 0;
  SightingSubmission? last;
  Object? createError;
  Object? listError;
  List<Sighting> items = const <Sighting>[];

  @override
  Future<String> create(String caseId, SightingSubmission s) async {
    creates++;
    last = s;
    if (createError != null) throw createError!;
    return 'sid-1';
  }

  @override
  Future<List<Sighting>> list(String caseId) async {
    if (listError != null) throw listError!;
    return items;
  }
}

Sighting _s(String id, DateTime t) => Sighting(
    sightingId: id, lat: 1, lon: 2, description: 'visto', reportedAt: t);

const UserProfile _profile = UserProfile(
  userSub: 'u',
  fullName: 'Ana Pérez',
  email: 'ana@example.com',
  phone: '+50255512345',
  country: 'GT',
  profile: 'Reportador',
  status: 'ACTIVE',
  whatsappVerified: true,
);

Submitted _valid({String lat = '14.6', String lon = '-90.5'}) => Submitted(
      lat: lat,
      lon: lon,
      description: 'Lo vi cerca del mercado',
      reporterEmail: 'ana@example.com',
      reporterPhone: '+50255512345',
    );

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('SightingFormBloc', () {
    late _FakeRepo repo;
    late SightingFormBloc bloc;
    setUp(() {
      repo = _FakeRepo();
      bloc = SightingFormBloc(
        repository: repo,
        caseId: 'c1',
        profile: _profile,
        clock: () => DateTime.utc(2025, 1, 1),
      );
    });
    tearDown(() => bloc.close());

    test('prefills reporter from the profile', () {
      expect(bloc.prefill.email, 'ana@example.com');
      expect(bloc.prefill.phone, '+50255512345');
      expect(bloc.prefill.name, 'Ana Pérez');
    });

    test('invalid form shows every error and does not call the API', () async {
      bloc.add(const Submitted(lat: 'abc', description: 'x'));
      await _settle();
      expect(repo.creates, 0);
      expect(bloc.state.status, SightingFormStatus.editing);
      expect(
          bloc.state.fieldErrors.keys,
          containsAll(<String>[
            'lat',
            'lon',
            'description',
            'reporterEmail',
            'reporterPhone',
            'media',
          ]));
      expect(bloc.state.fieldErrors['lat'], ValidationCode.invalidFormat);
    });

    test('future sighting time is rejected', () async {
      bloc.add(const MediaAdded(<String>['k1']));
      bloc.add(const Submitted(
        lat: '1',
        lon: '1',
        description: 'Lo vi cerca',
        seenAt: '2030-01-01 10:00',
        reporterEmail: 'a@b.co',
        reporterPhone: '+50255512345',
      ));
      await _settle();
      expect(bloc.state.fieldErrors['seenAt'], ValidationCode.inFuture);
      expect(repo.creates, 0);
    });

    test('more than 10 media keys is a media error', () async {
      bloc.add(MediaAdded(<String>[for (int i = 0; i < 11; i++) 'k$i']));
      bloc.add(_valid());
      await _settle();
      expect(bloc.state.fieldErrors['media'], ValidationCode.tooMany);
      expect(repo.creates, 0);
    });

    test('valid submit sends the keys and returns the sightingId', () async {
      bloc.add(const MediaAdded(<String>['k1', 'k2', 'k1']));
      bloc.add(_valid());
      await _settle();
      await _settle();
      expect(bloc.state.status, SightingFormStatus.success);
      expect(bloc.state.sightingId, 'sid-1');
      expect(repo.last!.mediaKeys, <String>['k1', 'k2']);
      expect(repo.last!.toJson()['reporter'],
          <String, dynamic>{'email': 'ana@example.com', 'phone': '+50255512345'});
    });

    test('API failure is kept in the state', () async {
      repo.createError = const ServerFailure(status: 500);
      bloc.add(const MediaAdded(<String>['k1']));
      bloc.add(_valid());
      await _settle();
      await _settle();
      expect(bloc.state.status, SightingFormStatus.failure);
      expect(bloc.state.failure, isA<ServerFailure>());
      expect(bloc.state.mediaKeys, <String>['k1']);
    });
  });

  group('SightingListBloc', () {
    test('loads sightings newest first', () async {
      final _FakeRepo repo = _FakeRepo()
        ..items = <Sighting>[
          _s('old', DateTime.utc(2025, 1, 1)),
          _s('new', DateTime.utc(2025, 3, 1)),
          _s('mid', DateTime.utc(2025, 2, 1)),
        ];
      final SightingListBloc bloc =
          SightingListBloc(repository: repo, caseId: 'c1');
      bloc.add(const Loaded());
      await bloc.stream.firstWhere((s) => s.status == SightingListStatus.loaded);
      expect(bloc.state.sightings.map((s) => s.sightingId),
          <String>['new', 'mid', 'old']);
      await bloc.close();
    });

    test('HTTP 403 gives the forbidden state', () async {
      final _FakeRepo repo = _FakeRepo()
        ..listError = const ForbiddenFailure(message: 'no');
      final SightingListBloc bloc =
          SightingListBloc(repository: repo, caseId: 'c1');
      bloc.add(const Loaded());
      await bloc.stream
          .firstWhere((s) => s.status == SightingListStatus.forbidden);
      expect(bloc.state.sightings, isEmpty);
      await bloc.close();
    });

    test('other failures give the failure state', () async {
      final _FakeRepo repo = _FakeRepo()
        ..listError = const NetworkFailure();
      final SightingListBloc bloc =
          SightingListBloc(repository: repo, caseId: 'c1');
      bloc.add(const Loaded());
      await bloc.stream.firstWhere((s) => s.status == SightingListStatus.failure);
      await bloc.close();
    });
  });
}
