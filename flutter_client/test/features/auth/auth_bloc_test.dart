import 'dart:async';
import 'dart:convert';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/auth/bloc/auth_bloc.dart';
import 'package:belen_star/features/auth/data/auth_repository.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements AuthRepository {}

String _jwt(Map<String, dynamic> claims) {
  String enc(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${enc({'alg': 'none'})}.${enc(claims)}.sig';
}

Session _session(Map<String, dynamic> claims) => Session(
      idToken: _jwt(claims),
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: DateTime.utc(2100),
    );

RegisterSubmitted _validRegister({String email = 'ana@example.com'}) =>
    RegisterSubmitted(
      fullName: 'Ana Gomez',
      email: email,
      phone: '+573001234567',
      country: 'CO',
      profile: 'Denunciante',
      password: 'Secret#123',
    );

void main() {
  late _MockRepo repo;
  late StreamController<Session?> changes;
  final staff = _session({
    'sub': 'u2',
    'cognito:groups': ['Administrador', 'Policia'],
  });
  final citizen = _session({
    'sub': 'u1',
    'cognito:groups': ['Denunciante'],
  });

  setUpAll(() => registerFallbackValue(const SignUpData(
      fullName: '', email: '', phone: '', country: '', profile: '')));

  setUp(() {
    repo = _MockRepo();
    changes = StreamController<Session?>.broadcast();
    when(() => repo.sessionChanges).thenAnswer((_) => changes.stream);
    when(() => repo.signOut()).thenAnswer((_) async {});
  });
  tearDown(() => changes.close());

  group('login', () {
    blocTest<AuthBloc, AuthState>(
      'success emits Authenticated with the token groups',
      setUp: () =>
          when(() => repo.signIn(any(), any())).thenAnswer((_) async => staff),
      build: () => AuthBloc(repo),
      act: (b) =>
          b.add(const LoginSubmitted(email: ' a@b.co ', password: 'pw')),
      expect: () => [
        const Unauthenticated(busy: true),
        Authenticated(session: staff, sub: 'u2', groups: {
          ProfileGroup.administrador,
          ProfileGroup.policia,
        }),
      ],
      verify: (_) => verify(() => repo.signIn('a@b.co', 'pw')).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'invalid email and empty password never call Cognito',
      build: () => AuthBloc(repo),
      act: (b) => b.add(const LoginSubmitted(email: 'nope', password: '')),
      expect: () => [
        const Unauthenticated(fieldErrors: {
          'email': ValidationCode.invalidFormat,
          'password': ValidationCode.required,
        }),
      ],
      verify: (_) => verifyNever(() => repo.signIn(any(), any())),
    );

    blocTest<AuthBloc, AuthState>(
      'failure shows the generic message',
      setUp: () => when(() => repo.signIn(any(), any())).thenThrow(
          const CognitoException(
              'NotAuthorizedException', CognitoClient.genericSignInMessage)),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'x')),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(message: CognitoClient.genericSignInMessage),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'token without sub signs out and shows the generic message',
      setUp: () => when(() => repo.signIn(any(), any()))
          .thenAnswer((_) async => _session({'cognito:groups': []})),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'x')),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(message: CognitoClient.genericSignInMessage),
      ],
      verify: (_) => verify(() => repo.signOut()).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'unconfirmed user is sent to the confirmation step',
      setUp: () => when(() => repo.signIn(any(), any())).thenThrow(
          const CognitoException('UserNotConfirmedException', 'Confirm')),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'x')),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(
            message: 'Confirm',
            step: AuthStep.confirmSignUp,
            email: 'a@b.co'),
      ],
    );
  });

  group('registration', () {
    blocTest<AuthBloc, AuthState>(
      'sign-up then confirmation code leads to registered',
      setUp: () {
        when(() => repo.signUp(any(), any())).thenAnswer(
            (_) async => const SignUpResult(userConfirmed: false));
        when(() => repo.confirmSignUp(any(), any())).thenAnswer((_) async {});
      },
      build: () => AuthBloc(repo),
      act: (b) async {
        b.add(_validRegister());
        await Future<void>.delayed(Duration.zero);
        b.add(const ConfirmCodeSubmitted(
            email: 'ana@example.com', code: '123456'));
      },
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(
            step: AuthStep.confirmSignUp, email: 'ana@example.com'),
        const Unauthenticated(
            step: AuthStep.confirmSignUp,
            email: 'ana@example.com',
            busy: true),
        const Unauthenticated(
            step: AuthStep.registered, email: 'ana@example.com'),
      ],
      verify: (_) =>
          verify(() => repo.confirmSignUp('ana@example.com', '123456'))
              .called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'already confirmed sign-up goes straight to registered',
      setUp: () => when(() => repo.signUp(any(), any()))
          .thenAnswer((_) async => const SignUpResult(userConfirmed: true)),
      build: () => AuthBloc(repo),
      act: (b) => b.add(_validRegister()),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(
            step: AuthStep.registered, email: 'ana@example.com'),
      ],
    );

    for (final entry in {
      'duplicate email': const CognitoException(
          'UsernameExistsException', 'An account with this email exists.'),
      'PHONE_ALREADY_VERIFIED': const CognitoException(
          'UserLambdaValidationException', 'PHONE_ALREADY_VERIFIED'),
    }.entries) {
      blocTest<AuthBloc, AuthState>(
        '${entry.key} emits the message without leaving the form step',
        setUp: () =>
            when(() => repo.signUp(any(), any())).thenThrow(entry.value),
        build: () => AuthBloc(repo),
        act: (b) => b.add(_validRegister()),
        expect: () => [
          const Unauthenticated(busy: true),
          Unauthenticated(message: entry.value.message),
        ],
        verify: (_) {
          // The form values travel in the event, not in state, so the screen
          // keeps them; the Bloc only sent them once.
          final data = verify(() => repo.signUp(captureAny(), any()))
              .captured
              .single as SignUpData;
          expect(data.email, 'ana@example.com');
          expect(data.phone, '+573001234567');
        },
      );
    }

    blocTest<AuthBloc, AuthState>(
      'invalid confirmation code never calls Cognito',
      build: () => AuthBloc(repo),
      act: (b) =>
          b.add(const ConfirmCodeSubmitted(email: 'a@b.co', code: '12')),
      expect: () => [
        const Unauthenticated(
            step: AuthStep.confirmSignUp,
            email: 'a@b.co',
            fieldErrors: {'code': ValidationCode.invalidFormat}),
      ],
      verify: (_) => verifyNever(() => repo.confirmSignUp(any(), any())),
    );

    blocTest<AuthBloc, AuthState>(
      'wrong confirmation code keeps the confirm step with the message',
      setUp: () => when(() => repo.confirmSignUp(any(), any())).thenThrow(
          const CognitoException('CodeMismatchException', 'Wrong code')),
      build: () => AuthBloc(repo),
      act: (b) =>
          b.add(const ConfirmCodeSubmitted(email: 'a@b.co', code: '123456')),
      expect: () => [
        const Unauthenticated(
            step: AuthStep.confirmSignUp, email: 'a@b.co', busy: true),
        const Unauthenticated(
            step: AuthStep.confirmSignUp,
            email: 'a@b.co',
            message: 'Wrong code'),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'resend confirmation stays on the confirm step',
      setUp: () =>
          when(() => repo.resendConfirmation(any())).thenAnswer((_) async {}),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const ResendConfirmationRequested('a@b.co')),
      expect: () => [
        const Unauthenticated(step: AuthStep.confirmSignUp, email: 'a@b.co'),
      ],
    );
  });

  group('forgot password', () {
    blocTest<AuthBloc, AuthState>(
      'invalid email does not call Cognito',
      build: () => AuthBloc(repo),
      act: (b) => b.add(const ForgotPasswordRequested('bad')),
      expect: () => [
        const Unauthenticated(
            fieldErrors: {'email': ValidationCode.invalidFormat}),
      ],
      verify: (_) => verifyNever(() => repo.forgotPassword(any())),
    );

    blocTest<AuthBloc, AuthState>(
      'request then confirm leads to passwordReset',
      setUp: () {
        when(() => repo.forgotPassword(any())).thenAnswer((_) async {});
        when(() => repo.confirmForgotPassword(any(), any(), any()))
            .thenAnswer((_) async {});
      },
      build: () => AuthBloc(repo),
      act: (b) async {
        b.add(const ForgotPasswordRequested('a@b.co'));
        await Future<void>.delayed(Duration.zero);
        b.add(const ForgotPasswordConfirmed(
            email: 'a@b.co', code: '123456', newPassword: 'New#Pass1'));
      },
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(step: AuthStep.resetCodeSent, email: 'a@b.co'),
        const Unauthenticated(
            step: AuthStep.resetCodeSent, email: 'a@b.co', busy: true),
        const Unauthenticated(step: AuthStep.passwordReset, email: 'a@b.co'),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'unknown user behaves like a sent code',
      setUp: () => when(() => repo.forgotPassword(any())).thenThrow(
          const CognitoException('UserNotFoundException', 'no user')),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const ForgotPasswordRequested('a@b.co')),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(step: AuthStep.resetCodeSent, email: 'a@b.co'),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'network failure is surfaced',
      setUp: () => when(() => repo.forgotPassword(any())).thenThrow(
          const CognitoException('Network', 'offline', isNetwork: true)),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const ForgotPasswordRequested('a@b.co')),
      expect: () => [
        const Unauthenticated(busy: true),
        const Unauthenticated(message: 'offline'),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'missing code or password does not call Cognito',
      build: () => AuthBloc(repo),
      act: (b) => b.add(const ForgotPasswordConfirmed(
          email: 'a@b.co', code: '1', newPassword: '')),
      expect: () => [
        const Unauthenticated(
            step: AuthStep.resetCodeSent,
            email: 'a@b.co',
            fieldErrors: {
              'code': ValidationCode.invalidFormat,
              'password': ValidationCode.required,
            }),
      ],
      verify: (_) =>
          verifyNever(() => repo.confirmForgotPassword(any(), any(), any())),
    );
  });

  group('session', () {
    blocTest<AuthBloc, AuthState>(
      'restore failure is unauthenticated',
      setUp: () => when(() => repo.restore()).thenThrow(StateError('boom')),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const AppStarted()),
      expect: () => [const Unauthenticated()],
    );

    blocTest<AuthBloc, AuthState>(
      'restored token without sub is unauthenticated',
      setUp: () => when(() => repo.restore())
          .thenAnswer((_) async => _session({'cognito:groups': []})),
      build: () => AuthBloc(repo),
      act: (b) => b.add(const AppStarted()),
      expect: () => [const Unauthenticated()],
    );

    blocTest<AuthBloc, AuthState>(
      'SignedOut after login returns to Unauthenticated',
      setUp: () => when(() => repo.signIn(any(), any()))
          .thenAnswer((_) async => citizen),
      build: () => AuthBloc(repo),
      act: (b) async {
        b.add(const LoginSubmitted(email: 'a@b.co', password: 'x'));
        await Future<void>.delayed(Duration.zero);
        b.add(const SignedOut());
      },
      skip: 2,
      expect: () => [const Unauthenticated()],
      verify: (_) => verify(() => repo.signOut()).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'SessionExpired clears the session',
      build: () => AuthBloc(repo),
      act: (b) => b.add(const SessionExpired()),
      expect: () => [const Unauthenticated()],
      verify: (_) => verify(() => repo.signOut()).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'a null session from the refresher becomes SessionExpired',
      build: () => AuthBloc(repo),
      act: (b) async {
        changes.add(null);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [const Unauthenticated()],
    );

    blocTest<AuthBloc, AuthState>(
      'SessionRefreshed replaces the session while authenticated',
      setUp: () => when(() => repo.restore()).thenAnswer((_) async => citizen),
      build: () => AuthBloc(repo),
      act: (b) async {
        b.add(const AppStarted());
        await Future<void>.delayed(Duration.zero);
        changes.add(staff);
      },
      wait: const Duration(milliseconds: 10),
      expect: () => [
        Authenticated(
            session: citizen, sub: 'u1', groups: {ProfileGroup.denunciante}),
        Authenticated(session: staff, sub: 'u2', groups: {
          ProfileGroup.administrador,
          ProfileGroup.policia,
        }),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'SessionRefreshed is ignored when unauthenticated',
      build: () => AuthBloc(repo),
      act: (b) => b.add(SessionRefreshed(citizen)),
      expect: () => <AuthState>[],
    );
  });
}
