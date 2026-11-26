import 'package:belen_star/core/auth/session.dart';
import 'package:equatable/equatable.dart';

sealed class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object?> get props => const [];
}

/// Restores a stored Session on application start (Req 5.11).
class AppStarted extends AuthEvent {
  const AppStarted();
}

class LoginSubmitted extends AuthEvent {
  const LoginSubmitted({required this.email, required this.password});
  final String email;
  final String password;
  @override
  List<Object?> get props => [email, password];
}

class RegisterSubmitted extends AuthEvent {
  const RegisterSubmitted({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.country,
    required this.profile,
    required this.password,
    this.document,
  });
  final String fullName;
  final String email;
  final String phone;
  final String country;
  final String profile;
  final String password;
  final String? document;
  @override
  List<Object?> get props =>
      [fullName, email, phone, country, profile, password, document];
}

class ConfirmCodeSubmitted extends AuthEvent {
  const ConfirmCodeSubmitted({required this.email, required this.code});
  final String email;
  final String code;
  @override
  List<Object?> get props => [email, code];
}

/// Asks Cognito to send the sign-up confirmation code again.
class ResendConfirmationRequested extends AuthEvent {
  const ResendConfirmationRequested(this.email);
  final String email;
  @override
  List<Object?> get props => [email];
}

class ForgotPasswordRequested extends AuthEvent {
  const ForgotPasswordRequested(this.email);
  final String email;
  @override
  List<Object?> get props => [email];
}

class ForgotPasswordConfirmed extends AuthEvent {
  const ForgotPasswordConfirmed({
    required this.email,
    required this.code,
    required this.newPassword,
  });
  final String email;
  final String code;
  final String newPassword;
  @override
  List<Object?> get props => [email, code, newPassword];
}

class SignedOut extends AuthEvent {
  const SignedOut();
}

/// The Session could not be refreshed: clear it.
class SessionExpired extends AuthEvent {
  const SessionExpired();
}

/// The Session tokens were renewed.
class SessionRefreshed extends AuthEvent {
  const SessionRefreshed(this.session);
  final Session session;
  @override
  List<Object?> get props => [session];
}
