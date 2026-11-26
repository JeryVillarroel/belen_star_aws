import 'package:belen_star/core/models/user_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/onboarding/bloc/onboarding_bloc.dart';
import 'package:belen_star/features/onboarding/data/users_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockUsers extends Mock implements UsersRepository {}

UserProfile _profile({bool verified = false}) => UserProfile(
      userSub: 's1',
      fullName: 'Ana Gomez',
      email: 'ana@example.com',
      phone: '+573001234567',
      country: 'CO',
      profile: 'Denunciante',
      status: 'ENABLED',
      whatsappVerified: verified,
    );

final _t0 = DateTime.utc(2025, 1, 1);
final _issue = CodeIssue(
  expiresAt: DateTime.utc(2025, 1, 1, 0, 10),
  resendAvailableAt: DateTime.utc(2025, 1, 1, 0, 1),
);

void main() {
  late _MockUsers repo;
  late DateTime now;

  setUp(() {
    repo = _MockUsers();
    now = _t0;
  });

  OnboardingBloc build({UserProfile? initial}) => OnboardingBloc(
        repository: repo,
        clock: () => now,
        tickInterval: const Duration(days: 1),
        initialProfile: initial,
      );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('verify error codes', () {
    // Requirement 6.7 to 6.8: each code keeps the Failure for the UI.
    final cases = <String, Failure>{
      'CODE_EXPIRED (6.8)': const CodeExpiredFailure(message: 'x'),
      'CODE_NOT_FOUND (6.8)': const CodeNotFoundFailure(message: 'x'),
      'CODE_ATTEMPTS_EXCEEDED (6.8)':
          const CodeAttemptsExceededFailure(message: 'x'),
    };
    for (final e in cases.entries) {
      blocTest<OnboardingBloc, OnboardingState>(
        '${e.key} keeps the failure and offers a new code',
        setUp: () => when(() => repo.verifyWhatsappCode(any())).thenThrow(e.value),
        build: build,
        act: (b) => b.add(const CodeSubmitted('123456')),
        verify: (b) {
          expect(b.state.status, OnboardingStatus.idle);
          expect(b.state.failure, e.value);
          expect(b.state.offerNewCode, isTrue);
        },
      );
    }

    blocTest<OnboardingBloc, OnboardingState>(
      'CODE_INCORRECT (6.7) reports remaining attempts, no new code offered',
      setUp: () => when(() => repo.verifyWhatsappCode(any())).thenThrow(
          const CodeIncorrectFailure(message: 'x', remainingAttempts: 2)),
      build: build,
      act: (b) => b.add(const CodeSubmitted(' 123456 ')),
      verify: (b) {
        expect(b.state.remainingAttempts, 2);
        expect(b.state.offerNewCode, isFalse);
        verify(() => repo.verifyWhatsappCode('123456')).called(1);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'a later attempt clears the previous failure while verifying',
      setUp: () {
        var calls = 0;
        when(() => repo.verifyWhatsappCode(any())).thenAnswer((_) async {
          if (calls++ == 0) {
            throw const CodeIncorrectFailure(message: 'x', remainingAttempts: 1);
          }
        });
        when(() => repo.getMe()).thenAnswer((_) async => _profile(verified: true));
      },
      build: build,
      act: (b) async {
        b.add(const CodeSubmitted('111111'));
        await settle();
        b.add(const CodeSubmitted('222222'));
      },
      verify: (b) {
        expect(b.state.status, OnboardingStatus.verified);
        expect(b.state.failure, isNull);
        expect(b.state.remainingAttempts, isNull);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'ALREADY_VERIFIED (6.12) on verify refreshes the profile',
      setUp: () {
        when(() => repo.verifyWhatsappCode(any()))
            .thenThrow(const AlreadyVerifiedFailure(message: 'x'));
        when(() => repo.getMe()).thenAnswer((_) async => _profile(verified: true));
      },
      build: build,
      act: (b) => b.add(const CodeSubmitted('123456')),
      verify: (b) {
        expect(b.state.status, OnboardingStatus.alreadyVerified);
        expect(b.state.profile!.whatsappVerified, isTrue);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'success keeps the local verified flag when the refresh fails',
      setUp: () {
        when(() => repo.verifyWhatsappCode(any())).thenAnswer((_) async {});
        when(() => repo.getMe())
            .thenThrow(const NetworkFailure());
      },
      build: () => build(initial: _profile()),
      act: (b) => b.add(const CodeSubmitted('123456')),
      verify: (b) {
        expect(b.state.status, OnboardingStatus.verified);
        expect(b.state.profile!.whatsappVerified, isTrue);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'invalid format sets codeInvalid and skips the API (6.6)',
      build: build,
      act: (b) => b.add(const CodeSubmitted('12a456')),
      verify: (b) {
        expect(b.state.codeInvalid, isTrue);
        verifyNever(() => repo.verifyWhatsappCode(any()));
      },
    );
  });

  group('request code error codes', () {
    blocTest<OnboardingBloc, OnboardingState>(
      'RESEND_TOO_SOON (6.9) disables resend for the returned seconds',
      setUp: () => when(() => repo.requestWhatsappCode()).thenThrow(
          const RateLimitedFailure(
              code: 'RESEND_TOO_SOON', message: 'x', retryAfterSeconds: 30)),
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) {
        expect(b.state.failure, isA<RateLimitedFailure>());
        expect(b.state.resendInSeconds, 30);
        expect(b.state.canRequestCode, isFalse);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'CODE_REQUEST_LIMIT_EXCEEDED (6.9) without seconds keeps the failure',
      setUp: () => when(() => repo.requestWhatsappCode()).thenThrow(
          const RateLimitedFailure(
              code: 'CODE_REQUEST_LIMIT_EXCEEDED', message: 'x')),
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) {
        expect((b.state.failure as RateLimitedFailure).code,
            'CODE_REQUEST_LIMIT_EXCEEDED');
        expect(b.state.status, OnboardingStatus.idle);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'WHATSAPP_NUMBER_INVALID (6.10) keeps the failure',
      setUp: () => when(() => repo.requestWhatsappCode())
          .thenThrow(const WhatsappNumberInvalidFailure(message: 'x')),
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) {
        expect(b.state.failure, isA<WhatsappNumberInvalidFailure>());
        expect(b.state.codeIssued, isFalse);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'PHONE_ALREADY_VERIFIED (6.11) keeps the failure',
      setUp: () => when(() => repo.requestWhatsappCode())
          .thenThrow(const PhoneAlreadyVerifiedFailure(message: 'x')),
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) =>
          expect(b.state.failure, isA<PhoneAlreadyVerifiedFailure>()),
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'ALREADY_VERIFIED (6.12) refreshes the profile and finishes',
      setUp: () {
        when(() => repo.requestWhatsappCode())
            .thenThrow(const AlreadyVerifiedFailure(message: 'x'));
        when(() => repo.getMe()).thenAnswer((_) async => _profile(verified: true));
      },
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) {
        expect(b.state.status, OnboardingStatus.alreadyVerified);
        verify(() => repo.getMe()).called(1);
      },
    );

    blocTest<OnboardingBloc, OnboardingState>(
      'server failure (6.13 generic) is kept without issuing a code',
      setUp: () => when(() => repo.requestWhatsappCode())
          .thenThrow(const ServerFailure(status: 502, step: 'kapso')),
      build: build,
      act: (b) => b.add(const CodeRequested()),
      verify: (b) {
        expect(b.state.failure, isA<ServerFailure>());
        expect(b.state.codeIssued, isFalse);
      },
    );
  });

  group('countdown and resend', () {
    test('resend is disabled until resendAvailableAt, expiry reaches zero',
        () async {
      when(() => repo.requestWhatsappCode()).thenAnswer((_) async => _issue);
      final b = build();
      addTearDown(b.close);

      b.add(const CodeRequested());
      await settle();
      expect(b.state.status, OnboardingStatus.idle);
      expect(b.state.codeIssued, isTrue);
      expect(b.state.resendInSeconds, 60);
      expect(b.state.expiresInSeconds, 600);
      expect(b.state.canRequestCode, isFalse);

      // A second request while counting down never reaches the API.
      b.add(const CodeRequested());
      await settle();
      verify(() => repo.requestWhatsappCode()).called(1);

      now = _t0.add(const Duration(seconds: 59));
      b.add(const Tick());
      await settle();
      expect(b.state.resendInSeconds, 1);
      expect(b.state.canRequestCode, isFalse);

      now = _t0.add(const Duration(seconds: 60));
      b.add(const Tick());
      await settle();
      expect(b.state.resendInSeconds, 0);
      expect(b.state.canRequestCode, isTrue);
      expect(b.state.offerNewCode, isFalse);

      now = _t0.add(const Duration(minutes: 10));
      b.add(const Tick());
      await settle();
      expect(b.state.expiresInSeconds, 0);
      expect(b.state.offerNewCode, isTrue);
    });

    test('resend after the countdown requests a new code', () async {
      when(() => repo.requestWhatsappCode()).thenAnswer((_) async => _issue);
      final b = build();
      addTearDown(b.close);

      b.add(const CodeRequested());
      await settle();
      now = _t0.add(const Duration(minutes: 2));
      b.add(const CodeRequested());
      await settle();
      verify(() => repo.requestWhatsappCode()).called(2);
    });

    blocTest<OnboardingBloc, OnboardingState>(
      'ProfileRequested failure keeps the previous profile',
      setUp: () => when(() => repo.getMe()).thenThrow(const NetworkFailure()),
      build: () => build(initial: _profile()),
      act: (b) => b.add(const ProfileRequested()),
      verify: (b) {
        expect(b.state.profile, _profile());
        expect(b.state.failure, isA<NetworkFailure>());
      },
    );
  });
}
