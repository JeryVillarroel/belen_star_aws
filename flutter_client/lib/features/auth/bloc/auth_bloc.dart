import 'dart:async';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/jwt.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/validation/validators.dart';
import 'package:belen_star/features/auth/bloc/auth_event.dart';
import 'package:belen_star/features/auth/bloc/auth_state.dart';
import 'package:belen_star/features/auth/data/auth_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

export 'package:belen_star/features/auth/bloc/auth_event.dart';
export 'package:belen_star/features/auth/bloc/auth_state.dart';

/// Session lifecycle: restore, login, registration, password reset, sign out.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._repo) : super(const AuthUnknown()) {
    on<AppStarted>(_onStarted);
    on<LoginSubmitted>(_onLogin);
    on<RegisterSubmitted>(_onRegister);
    on<ConfirmCodeSubmitted>(_onConfirm);
    on<ResendConfirmationRequested>(_onResend);
    on<ForgotPasswordRequested>(_onForgot);
    on<ForgotPasswordConfirmed>(_onForgotConfirmed);
    on<SignedOut>(_onSignedOut);
    on<SessionExpired>((e, emit) async {
      await _repo.signOut();
      emit(const Unauthenticated());
    });
    on<SessionRefreshed>(_onRefreshed);
    _sub = _repo.sessionChanges.listen((s) {
      if (isClosed) return;
      add(s == null ? const SessionExpired() : SessionRefreshed(s));
    });
  }

  final AuthRepository _repo;
  StreamSubscription<Session?>? _sub;

  /// Builds the signed-in state from the ID token claims, or null when the
  /// token has no subject.
  static Authenticated? authenticatedFrom(Session session) {
    final claims = Jwt.decodeClaims(session.idToken);
    final sub = claims.sub;
    if (sub == null) return null;
    return Authenticated(session: session, sub: sub, groups: claims.groups);
  }

  Future<void> _onStarted(AppStarted e, Emitter<AuthState> emit) async {
    Session? s;
    try {
      s = await _repo.restore();
    } catch (_) {
      s = null;
    }
    emit(s == null
        ? const Unauthenticated()
        : (authenticatedFrom(s) ?? const Unauthenticated()));
  }

  Future<void> _onLogin(LoginSubmitted e, Emitter<AuthState> emit) async {
    final email = e.email.trim();
    if (validateEmail(email) != null || e.password.isEmpty) {
      emit(Unauthenticated(fieldErrors: {
        if (validateEmail(email) != null) 'email': validateEmail(email)!,
        if (e.password.isEmpty) 'password': ValidationCode.required,
      }));
      return;
    }
    emit(const Unauthenticated(busy: true));
    try {
      final s = await _repo.signIn(email, e.password);
      final auth = authenticatedFrom(s);
      if (auth == null) {
        await _repo.signOut();
        emit(const Unauthenticated(
            message: CognitoClient.genericSignInMessage));
        return;
      }
      emit(auth);
    } on CognitoException catch (ex) {
      emit(ex.isUserNotConfirmed
          ? Unauthenticated(
              message: ex.message, step: AuthStep.confirmSignUp, email: email)
          : Unauthenticated(message: ex.message));
    }
  }

  Future<void> _onRegister(
      RegisterSubmitted e, Emitter<AuthState> emit) async {
    final errors = validateRegistration(RegistrationInput(
      fullName: e.fullName,
      email: e.email,
      phone: e.phone,
      country: e.country,
      document: e.document,
      profile: e.profile,
      password: e.password,
    ));
    if (errors.isNotEmpty) {
      emit(Unauthenticated(fieldErrors: errors));
      return;
    }
    emit(const Unauthenticated(busy: true));
    final email = e.email.trim();
    try {
      final r = await _repo.signUp(
        SignUpData(
          fullName: e.fullName.trim(),
          email: email,
          phone: e.phone,
          country: e.country,
          profile: e.profile,
          document: e.document,
        ),
        e.password,
      );
      emit(Unauthenticated(
        step: r.userConfirmed ? AuthStep.registered : AuthStep.confirmSignUp,
        email: email,
      ));
    } on CognitoException catch (ex) {
      emit(Unauthenticated(message: ex.message));
    }
  }

  Future<void> _onConfirm(
      ConfirmCodeSubmitted e, Emitter<AuthState> emit) async {
    final codeError = validateVerificationCode(e.code.trim());
    if (codeError != null) {
      emit(Unauthenticated(
          step: AuthStep.confirmSignUp,
          email: e.email,
          fieldErrors: {'code': codeError}));
      return;
    }
    emit(Unauthenticated(
        step: AuthStep.confirmSignUp, email: e.email, busy: true));
    try {
      await _repo.confirmSignUp(e.email, e.code);
      emit(Unauthenticated(step: AuthStep.registered, email: e.email));
    } on CognitoException catch (ex) {
      emit(Unauthenticated(
          step: AuthStep.confirmSignUp, email: e.email, message: ex.message));
    }
  }

  Future<void> _onResend(
      ResendConfirmationRequested e, Emitter<AuthState> emit) async {
    try {
      await _repo.resendConfirmation(e.email);
      emit(Unauthenticated(step: AuthStep.confirmSignUp, email: e.email));
    } on CognitoException catch (ex) {
      emit(Unauthenticated(
          step: AuthStep.confirmSignUp, email: e.email, message: ex.message));
    }
  }

  Future<void> _onForgot(
      ForgotPasswordRequested e, Emitter<AuthState> emit) async {
    final email = e.email.trim();
    final err = validateEmail(email);
    if (err != null) {
      emit(Unauthenticated(fieldErrors: {'email': err}));
      return;
    }
    emit(const Unauthenticated(busy: true));
    try {
      await _repo.forgotPassword(email);
      emit(Unauthenticated(step: AuthStep.resetCodeSent, email: email));
    } on CognitoException catch (ex) {
      // Do not reveal whether the email exists: only network and rate
      // failures are surfaced; unknown users behave like a sent code.
      if (ex.type == 'UserNotFoundException') {
        emit(Unauthenticated(step: AuthStep.resetCodeSent, email: email));
      } else {
        emit(Unauthenticated(message: ex.message));
      }
    }
  }

  Future<void> _onForgotConfirmed(
      ForgotPasswordConfirmed e, Emitter<AuthState> emit) async {
    final errors = <String, String>{
      if (validateVerificationCode(e.code.trim()) != null)
        'code': validateVerificationCode(e.code.trim())!,
      if (e.newPassword.isEmpty) 'password': ValidationCode.required,
    };
    if (errors.isNotEmpty) {
      emit(Unauthenticated(
          step: AuthStep.resetCodeSent, email: e.email, fieldErrors: errors));
      return;
    }
    emit(Unauthenticated(
        step: AuthStep.resetCodeSent, email: e.email, busy: true));
    try {
      await _repo.confirmForgotPassword(e.email, e.code, e.newPassword);
      emit(Unauthenticated(step: AuthStep.passwordReset, email: e.email));
    } on CognitoException catch (ex) {
      emit(Unauthenticated(
          step: AuthStep.resetCodeSent, email: e.email, message: ex.message));
    }
  }

  Future<void> _onSignedOut(SignedOut e, Emitter<AuthState> emit) async {
    await _repo.signOut();
    emit(const Unauthenticated());
  }

  void _onRefreshed(SessionRefreshed e, Emitter<AuthState> emit) {
    final current = state;
    if (current is! Authenticated) return;
    final next = authenticatedFrom(e.session);
    emit(next ??
        Authenticated(
            session: e.session, sub: current.sub, groups: current.groups));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
