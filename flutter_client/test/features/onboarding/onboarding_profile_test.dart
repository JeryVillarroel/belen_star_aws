import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:belen_star/features/profile/bloc/profile_bloc.dart';

UserProfile _profile({bool verified = false, String phone = '+573001234567'}) =>
    UserProfile(
      userSub: 's1',
      fullName: 'Ana Gomez',
      email: 'ana@example.com',
      phone: phone,
      country: 'CO',
      profile: 'Denunciante',
      status: 'ENABLED',
      whatsappVerified: verified,
    );

class _Repo implements UsersRepository {
  UserProfile me = _profile();
  Failure? codeFail;
  Failure? verifyFail;
  Failure? updateFail;
  UserProfile? updateResult;
  CodeIssue issue = CodeIssue(
    expiresAt: DateTime.utc(2025, 1, 1, 0, 10),
    resendAvailableAt: DateTime.utc(2025, 1, 1, 0, 1),
  );
  int getMeCalls = 0;
  int verifyCalls = 0;
  final List<Map<String, dynamic>> updates = [];

  @override
  Future<UserProfile> getMe() async {
    getMeCalls++;
    return me;
  }

  @override
  Future<UserProfile> updateMe(Map<String, dynamic> changes) async {
    updates.add(changes);
    if (updateFail != null) throw updateFail!;
    return updateResult ?? me;
  }

  @override
  Future<CodeIssue> requestWhatsappCode() async {
    if (codeFail != null) throw codeFail!;
    return issue;
  }

  @override
  Future<void> verifyWhatsappCode(String code) async {
    verifyCalls++;
    if (verifyFail != null) throw verifyFail!;
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('OnboardingBloc', () {
    late _Repo repo;
    late DateTime now;
    late OnboardingBloc bloc;

    setUp(() {
      repo = _Repo();
      now = DateTime.utc(2025, 1, 1);
      bloc = OnboardingBloc(
        repository: repo,
        clock: () => now,
        tickInterval: const Duration(days: 1),
      );
    });
    tearDown(() => bloc.close());

    test('ProfileRequested keeps the profile in state', () async {
      bloc.add(const ProfileRequested());
      await _settle();
      expect(bloc.state.profile, repo.me);
    });

    test('CodeRequested sets countdowns and disables resend until due',
        () async {
      bloc.add(const CodeRequested());
      await _settle();
      expect(bloc.state.resendInSeconds, 60);
      expect(bloc.state.expiresInSeconds, 600);
      expect(bloc.state.canRequestCode, isFalse);
      bloc.add(const CodeRequested()); // ignored while counting down
      await _settle();
      now = DateTime.utc(2025, 1, 1, 0, 1);
      bloc.add(const Tick());
      await _settle();
      expect(bloc.state.resendInSeconds, 0);
      expect(bloc.state.canRequestCode, isTrue);
    });

    test('a code that is not 6 digits never reaches the API', () async {
      bloc.add(const CodeSubmitted('12345'));
      await _settle();
      expect(bloc.state.codeInvalid, isTrue);
      expect(repo.verifyCalls, 0);
    });

    test('CODE_INCORRECT keeps remaining attempts', () async {
      repo.verifyFail = const CodeIncorrectFailure(
          message: 'x', remainingAttempts: 3);
      bloc.add(const CodeSubmitted('123456'));
      await _settle();
      expect(bloc.state.remainingAttempts, 3);
      expect(bloc.state.failure, isA<CodeIncorrectFailure>());
    });

    test('expired code offers a new request', () async {
      repo.verifyFail = const CodeExpiredFailure(message: 'x');
      bloc.add(const CodeSubmitted('123456'));
      await _settle();
      expect(bloc.state.offerNewCode, isTrue);
    });

    test('RESEND_TOO_SOON starts a countdown from the returned seconds',
        () async {
      repo.codeFail = const RateLimitedFailure(
          code: 'RESEND_TOO_SOON', message: 'x', retryAfterSeconds: 42);
      bloc.add(const CodeRequested());
      await _settle();
      expect(bloc.state.resendInSeconds, 42);
      expect(bloc.state.canRequestCode, isFalse);
    });

    test('success refreshes the profile and ends in verified', () async {
      repo.me = _profile(verified: true);
      bloc.add(const CodeSubmitted('123456'));
      await _settle();
      expect(bloc.state.status, OnboardingStatus.verified);
      expect(bloc.state.profile!.whatsappVerified, isTrue);
    });

    test('ALREADY_VERIFIED refreshes the profile and finishes', () async {
      repo.me = _profile(verified: true);
      repo.codeFail = const AlreadyVerifiedFailure(message: 'x');
      bloc.add(const CodeRequested());
      await _settle();
      expect(bloc.state.status, OnboardingStatus.alreadyVerified);
      expect(repo.getMeCalls, 1);
    });
  });

  group('ProfileBloc', () {
    late _Repo repo;
    late ProfileBloc bloc;

    setUp(() {
      repo = _Repo()..me = _profile(verified: true);
      bloc = ProfileBloc(repository: repo, initialProfile: repo.me);
    });
    tearDown(() => bloc.close());

    Map<String, dynamic> edited({String? name, String? phone}) => {
          'fullName': name ?? 'Ana Gomez',
          'phone': phone ?? '+573001234567',
          'country': 'CO',
          'document': '',
        };

    test('sends only changed fields', () async {
      repo.updateResult = _profile(verified: true).copyWith(fullName: 'Ana B');
      bloc.add(ProfileSaved(edited(name: 'Ana B')));
      await _settle();
      expect(repo.updates, [
        {'fullName': 'Ana B'}
      ]);
      expect(bloc.state.profile!.fullName, 'Ana B');
      expect(bloc.state.navigateToOnboarding, isFalse);
    });

    test('invalid values do not call the API', () async {
      bloc.add(ProfileSaved(edited(phone: '123')));
      await _settle();
      expect(repo.updates, isEmpty);
      expect(bloc.state.fieldErrors.containsKey('phone'), isTrue);
    });

    test('phone change that unverifies navigates to onboarding', () async {
      repo.updateResult = _profile(phone: '+573009999999');
      bloc.add(ProfileSaved(edited(phone: '+573009999999')));
      await _settle();
      expect(bloc.state.navigateToOnboarding, isTrue);
    });

    test('409 PHONE_ALREADY_VERIFIED keeps previous values', () async {
      repo.updateFail = const PhoneAlreadyVerifiedFailure(message: 'x');
      bloc.add(ProfileSaved(edited(phone: '+573009999999')));
      await _settle();
      expect(bloc.state.phoneTaken, isTrue);
      expect(bloc.state.profile!.phone, '+573001234567');
    });

    test('changedProfileFields ignores a blank document when none exists', () {
      expect(changedProfileFields(_profile(), edited()), isEmpty);
    });
  });
}
