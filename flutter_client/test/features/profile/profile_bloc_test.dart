import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:belen_star/features/profile/bloc/profile_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockUsers extends Mock implements UsersRepository {}

UserProfile _profile({
  bool verified = true,
  String phone = '+573001234567',
  String name = 'Ana Gomez',
}) =>
    UserProfile(
      userSub: 's1',
      fullName: name,
      email: 'ana@example.com',
      phone: phone,
      country: 'CO',
      profile: 'Denunciante',
      status: 'ENABLED',
      whatsappVerified: verified,
    );

Map<String, dynamic> _edited({String? name, String? phone, String? country}) =>
    {
      'fullName': name ?? 'Ana Gomez',
      'phone': phone ?? '+573001234567',
      'country': country ?? 'CO',
      'document': '',
    };

void main() {
  late _MockUsers repo;

  setUp(() {
    repo = _MockUsers();
    registerFallbackValue(<String, dynamic>{});
  });

  blocTest<ProfileBloc, ProfileState>(
    'ProfileLoaded with a profile makes no request',
    build: () => ProfileBloc(repository: repo),
    act: (b) => b.add(ProfileLoaded(profile: _profile())),
    expect: () =>
        [ProfileState(status: ProfileStatus.ready, profile: _profile())],
    verify: (_) => verifyNever(() => repo.getMe()),
  );

  blocTest<ProfileBloc, ProfileState>(
    'ProfileLoaded without a profile calls GET /users/me',
    setUp: () => when(() => repo.getMe()).thenAnswer((_) async => _profile()),
    build: () => ProfileBloc(repository: repo),
    act: (b) => b.add(const ProfileLoaded()),
    expect: () => [
      const ProfileState(status: ProfileStatus.loading),
      ProfileState(status: ProfileStatus.ready, profile: _profile()),
    ],
  );

  blocTest<ProfileBloc, ProfileState>(
    'unchanged values make no request',
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited())),
    verify: (_) => verifyNever(() => repo.updateMe(any())),
  );

  blocTest<ProfileBloc, ProfileState>(
    'sends only the changed fields and counts the save',
    setUp: () => when(() => repo.updateMe(any()))
        .thenAnswer((_) async => _profile(name: 'Ana B')),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(name: ' Ana B '))),
    expect: () => [
      ProfileState(status: ProfileStatus.saving, profile: _profile()),
      ProfileState(
          status: ProfileStatus.ready,
          profile: _profile(name: 'Ana B'),
          saveCount: 1),
    ],
    verify: (_) => verify(() => repo.updateMe({'fullName': 'Ana B'})).called(1),
  );

  blocTest<ProfileBloc, ProfileState>(
    'two changed fields are both sent, unchanged ones are not',
    setUp: () => when(() => repo.updateMe(any()))
        .thenAnswer((_) async => _profile(name: 'Ana B')),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(name: 'Ana B', country: 'MX'))),
    verify: (_) => verify(
        () => repo.updateMe({'fullName': 'Ana B', 'country': 'MX'})).called(1),
  );

  blocTest<ProfileBloc, ProfileState>(
    'invalid changed field reports the error and skips the API',
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(phone: '123'))),
    verify: (b) {
      expect(b.state.fieldErrors.keys, ['phone']);
      verifyNever(() => repo.updateMe(any()));
    },
  );

  blocTest<ProfileBloc, ProfileState>(
    'phone change that leaves the profile unverified goes to onboarding',
    setUp: () => when(() => repo.updateMe(any())).thenAnswer(
        (_) async => _profile(verified: false, phone: '+573009999999')),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(phone: '+573009999999'))),
    verify: (b) {
      expect(b.state.navigateToOnboarding, isTrue);
      expect(b.state.profile!.phone, '+573009999999');
      verify(() => repo.updateMe({'phone': '+573009999999'})).called(1);
    },
  );

  blocTest<ProfileBloc, ProfileState>(
    '409 PHONE_ALREADY_VERIFIED keeps the previous profile',
    setUp: () => when(() => repo.updateMe(any()))
        .thenThrow(const PhoneAlreadyVerifiedFailure(message: 'x', status: 409)),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(phone: '+573009999999'))),
    expect: () => [
      ProfileState(status: ProfileStatus.saving, profile: _profile()),
      ProfileState(
        status: ProfileStatus.ready,
        profile: _profile(),
        failure: const PhoneAlreadyVerifiedFailure(message: 'x', status: 409),
      ),
    ],
    verify: (b) {
      expect(b.state.phoneTaken, isTrue);
      expect(b.state.navigateToOnboarding, isFalse);
    },
  );

  blocTest<ProfileBloc, ProfileState>(
    '400 validation failure exposes the API field errors',
    setUp: () => when(() => repo.updateMe(any())).thenThrow(
        const ValidationFailure(
            message: 'x', fieldErrors: {'fullName': 'too long'})),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(name: 'Other'))),
    verify: (b) {
      expect(b.state.fieldErrors, {'fullName': 'too long'});
      expect(b.state.profile, _profile());
    },
  );

  blocTest<ProfileBloc, ProfileState>(
    'network failure keeps the previous profile and the failure',
    setUp: () =>
        when(() => repo.updateMe(any())).thenThrow(const NetworkFailure()),
    build: () => ProfileBloc(repository: repo, initialProfile: _profile()),
    act: (b) => b.add(ProfileSaved(_edited(name: 'Other'))),
    verify: (b) {
      expect(b.state.failure, isA<NetworkFailure>());
      expect(b.state.profile, _profile());
    },
  );

  test('changesPhone detects a phone key only', () {
    expect(changesPhone({'phone': '+1'}), isTrue);
    expect(changesPhone({'fullName': 'x'}), isFalse);
  });
}
