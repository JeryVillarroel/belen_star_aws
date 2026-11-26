import 'dart:async';
import 'dart:convert';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/domain/profile_group.dart';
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

void main() {
  late _MockRepo repo;
  late StreamController<Session?> changes;
  final session = Session(
    idToken: _jwt({
      'sub': 'u1',
      'cognito:groups': ['Denunciante'],
    }),
    accessToken: 'a',
    refreshToken: 'r',
    expiresAt: DateTime.utc(2100),
  );

  setUpAll(() => registerFallbackValue(const SignUpData(
      fullName: '', email: '', phone: '', country: '', profile: '')));

  setUp(() {
    repo = _MockRepo();
    changes = StreamController<Session?>.broadcast();
    when(() => repo.sessionChanges).thenAnswer((_) => changes.stream);
    when(() => repo.signOut()).thenAnswer((_) async {});
  });

  blocTest<AuthBloc, AuthState>(
    'AppStarted restores a stored session',
    setUp: () => when(() => repo.restore()).thenAnswer((_) async => session),
    build: () => AuthBloc(repo),
    act: (b) => b.add(const AppStarted()),
    expect: () => [
      Authenticated(
          session: session, sub: 'u1', groups: {ProfileGroup.denunciante}),
    ],
  );

  blocTest<AuthBloc, AuthState>(
    'AppStarted without session is unauthenticated',
    setUp: () => when(() => repo.restore()).thenAnswer((_) async => null),
    build: () => AuthBloc(repo),
    act: (b) => b.add(const AppStarted()),
    expect: () => [const Unauthenticated()],
  );

  blocTest<AuthBloc, AuthState>(
    'login failure shows the Cognito message',
    setUp: () => when(() => repo.signIn(any(), any())).thenThrow(
        const CognitoException('NotAuthorizedException', 'Nope')),
    build: () => AuthBloc(repo),
    act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'x')),
    expect: () => [
      const Unauthenticated(busy: true),
      const Unauthenticated(message: 'Nope'),
    ],
  );

  blocTest<AuthBloc, AuthState>(
    'invalid registration does not call Cognito',
    build: () => AuthBloc(repo),
    act: (b) => b.add(const RegisterSubmitted(
        fullName: '',
        email: 'bad',
        phone: '1',
        country: 'co',
        profile: '',
        password: '')),
    verify: (_) => verifyNever(() => repo.signUp(any(), any())),
    expect: () => [isA<Unauthenticated>()
        .having((s) => s.fieldErrors.keys.toSet(), 'fields',
            {'fullName', 'email', 'phone', 'country', 'profile', 'password'})],
  );

  blocTest<AuthBloc, AuthState>(
    'SignedOut clears the session',
    build: () => AuthBloc(repo),
    act: (b) => b.add(const SignedOut()),
    expect: () => [const Unauthenticated()],
    verify: (_) => verify(() => repo.signOut()).called(1),
  );
}
