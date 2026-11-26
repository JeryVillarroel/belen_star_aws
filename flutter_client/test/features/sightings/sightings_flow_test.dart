import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/sightings/bloc/sighting_form_bloc.dart';
import 'package:belen_star/features/sightings/bloc/sighting_list_bloc.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';

class _Repo implements SightingsRepository {
  int creates = 0;
  SightingSubmission? last;
  Object? listError;
  List<Sighting> items = const <Sighting>[];

  @override
  Future<String> create(String caseId, SightingSubmission s) async {
    creates++;
    last = s;
    return 'sid';
  }

  @override
  Future<List<Sighting>> list(String caseId) async {
    if (listError != null) throw listError!;
    return items;
  }
}

const UserProfile _profile = UserProfile(
  userSub: 'u',
  fullName: 'Ana',
  email: 'ana@example.com',
  phone: '+50255512345',
  country: 'GT',
  profile: 'Reportador',
  status: 'ACTIVE',
  whatsappVerified: true,
);

Future<void> _settle() => Future<void>.delayed(Duration.zero);

SightingFormBloc _form(_Repo repo) => SightingFormBloc(
      repository: repo,
      caseId: 'c1',
      profile: _profile,
      clock: () => DateTime.utc(2025, 1, 1),
    );

void main() {
  // Validates: Requirements 13.5, 13.6, 13.7, 13.12
  test('invalid submit reports field errors and makes no API call', () async {
    final repo = _Repo();
    final bloc = _form(repo);
    bloc.add(const Submitted(lat: '95', lon: '-200', description: ''));
    await _settle();
    expect(repo.creates, 0);
    expect(bloc.state.status, SightingFormStatus.editing);
    expect(bloc.state.fieldErrors, isNotEmpty);
    expect(bloc.state.fieldErrors.containsKey('lat'), isTrue);
    expect(bloc.state.fieldErrors.containsKey('lon'), isTrue);
    expect(bloc.state.fieldErrors.containsKey('description'), isTrue);
    await bloc.close();
  });

  test('valid submit calls the API once with the media keys', () async {
    final repo = _Repo();
    final bloc = _form(repo);
    bloc.add(const MediaAdded(<String>['a', 'b']));
    bloc.add(const Submitted(
      lat: '14.6',
      lon: '-90.5',
      description: 'Lo vi cerca del mercado',
      reporterEmail: 'ana@example.com',
      reporterPhone: '+50255512345',
    ));
    await _settle();
    await _settle();
    expect(repo.creates, 1);
    expect(repo.last!.mediaKeys, <String>['a', 'b']);
    expect(bloc.state.status, SightingFormStatus.success);
    expect(bloc.state.fieldErrors, isEmpty);
    await bloc.close();
  });

  test('missing media is a field error', () async {
    final repo = _Repo();
    final bloc = _form(repo);
    bloc.add(const Submitted(
      lat: '14.6',
      lon: '-90.5',
      description: 'Lo vi cerca del mercado',
      reporterEmail: 'ana@example.com',
      reporterPhone: '+50255512345',
    ));
    await _settle();
    expect(repo.creates, 0);
    expect(bloc.state.fieldErrors['media'], ValidationCode.required);
    await bloc.close();
  });

  test('list is newest first and keeps the likely-match flag', () async {
    final repo = _Repo()
      ..items = <Sighting>[
        Sighting(
            sightingId: 'a',
            lat: 1,
            lon: 2,
            description: 'x',
            reportedAt: DateTime.utc(2025, 1, 1)),
        Sighting(
            sightingId: 'b',
            lat: 1,
            lon: 2,
            description: 'x',
            reportedAt: DateTime.utc(2025, 2, 1),
            matchScore: 0.9,
            likelyMatch: true),
      ];
    final bloc = SightingListBloc(repository: repo, caseId: 'c1');
    bloc.add(const Loaded());
    await bloc.stream.firstWhere((s) => s.status == SightingListStatus.loaded);
    expect(bloc.state.sightings.map((s) => s.sightingId), <String>['b', 'a']);
    expect(bloc.state.sightings.first.likelyMatch, isTrue);
    expect(bloc.state.sightings.last.likelyMatch, isFalse);
    await bloc.close();
  });

  test('likelyMatch is parsed from JSON', () {
    final s = Sighting.fromJson(<String, dynamic>{
      'sightingId': 's',
      'description': 'x',
      'location': <String, dynamic>{'lat': 1, 'lon': 2},
      'createdAt': '2025-01-01T00:00:00Z',
      'matchScore': 0.8,
      'likelyMatch': true,
    });
    expect(s.likelyMatch, isTrue);
    expect(s.matchScore, 0.8);
  });

  test('403 produces the forbidden state', () async {
    final repo = _Repo()..listError = const ForbiddenFailure(message: 'no');
    final bloc = SightingListBloc(repository: repo, caseId: 'c1');
    bloc.add(const Loaded());
    await bloc.stream
        .firstWhere((s) => s.status == SightingListStatus.forbidden);
    expect(bloc.state.sightings, isEmpty);
    await bloc.close();
  });
}
