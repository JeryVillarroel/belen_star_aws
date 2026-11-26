// ignore_for_file: prefer_initializing_formals
import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/features/auth/data/session_token_refresher.dart';

/// Authentication operations over Cognito and the stored Session.
/// Passwords are only passed to Cognito and never stored (Req 5.12).
class AuthRepository {
  AuthRepository({
    required CognitoClient cognito,
    required SessionStore store,
    required SessionTokenRefresher refresher,
    DateTime Function()? now,
  })  : _cognito = cognito,
        _store = store,
        _refresher = refresher,
        _now = now ?? DateTime.now;

  final CognitoClient _cognito;
  final SessionStore _store;
  final SessionTokenRefresher _refresher;
  final DateTime Function() _now;

  /// Session changes caused by token refresh (value) or expiry (null).
  Stream<Session?> get sessionChanges => _refresher.changes;

  /// Restores a stored Session, refreshing it when needed (Req 5.11).
  /// Returns null when there is no usable Session.
  Future<Session?> restore() async {
    final stored = await _store.load();
    switch (SessionStore.decide(stored, _now())) {
      case RestoreDecision.none:
        if (stored != null) await _store.clear();
        return null;
      case RestoreDecision.useAsIs:
        _refresher.setSession(stored);
        return stored;
      case RestoreDecision.refresh:
        _refresher.setSession(stored);
        try {
          await _refresher.refresh();
          return _refresher.session;
        } catch (_) {
          _refresher.setSession(null);
          await _store.clear();
          return null;
        }
    }
  }

  Future<Session> signIn(String email, String password) async {
    final s = await _cognito.signIn(email.trim(), password);
    _refresher.setSession(s);
    await _store.save(s);
    return s;
  }

  Future<SignUpResult> signUp(SignUpData data, String password) =>
      _cognito.signUp(data, password);

  Future<void> confirmSignUp(String email, String code) =>
      _cognito.confirmSignUp(email.trim(), code.trim());

  Future<void> resendConfirmation(String email) =>
      _cognito.resendConfirmation(email.trim());

  Future<void> forgotPassword(String email) =>
      _cognito.forgotPassword(email.trim());

  Future<void> confirmForgotPassword(
          String email, String code, String newPassword) =>
      _cognito.confirmForgotPassword(email.trim(), code.trim(), newPassword);

  /// Clears the Session from memory and storage (Req 5.10).
  Future<void> signOut() async {
    _refresher.setSession(null);
    await _store.clear();
  }
}
