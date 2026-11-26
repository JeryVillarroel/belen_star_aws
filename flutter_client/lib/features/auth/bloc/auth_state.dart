import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:equatable/equatable.dart';

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => const [];
}

/// Before the stored Session has been checked.
class AuthUnknown extends AuthState {
  const AuthUnknown();
}

/// Step of the sign-up and password-reset flows shown to an anonymous user.
enum AuthStep {
  none,

  /// Sign-up needs the email confirmation code.
  confirmSignUp,

  /// Sign-up finished: go to login.
  registered,

  /// Reset code sent: ask for code and new password.
  resetCodeSent,

  /// Password changed: go to login.
  passwordReset,
}

class Unauthenticated extends AuthState {
  const Unauthenticated({
    this.message,
    this.step = AuthStep.none,
    this.email,
    this.fieldErrors = const {},
    this.busy = false,
  });

  /// Failure or info message from Cognito, shown to the user.
  final String? message;
  final AuthStep step;

  /// Email of the in-progress confirmation or reset flow.
  final String? email;

  /// Invalid registration fields (field name to validation code).
  final Map<String, String> fieldErrors;
  final bool busy;

  @override
  List<Object?> get props => [message, step, email, fieldErrors, busy];
}

class Authenticated extends AuthState {
  const Authenticated({
    required this.session,
    required this.sub,
    required this.groups,
  });

  final Session session;
  final String sub;
  final Set<ProfileGroup> groups;

  @override
  List<Object?> get props => [session, sub, groups];
}
