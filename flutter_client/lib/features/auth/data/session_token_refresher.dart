import 'dart:async';

import 'package:belen_star/core/auth/cognito_client.dart';
import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/network/token_refresher.dart';

/// [TokenRefresher] backed by [CognitoClient] and [SessionStore].
///
/// Keeps the current [Session] in memory so the network layer can read the ID
/// token synchronously. Emits on [changes]: the new Session after a refresh,
/// or `null` when the Session expired (Req 4.3, 4.4).
class SessionTokenRefresher implements TokenRefresher {
  SessionTokenRefresher(this._cognito, this._store);

  final CognitoClient _cognito;
  final SessionStore _store;
  final StreamController<Session?> _changes =
      StreamController<Session?>.broadcast();

  Session? _session;
  Future<String>? _inFlight;

  Session? get session => _session;

  /// `Session` after a refresh, `null` after the Session expired.
  Stream<Session?> get changes => _changes.stream;

  /// Sets the Session without notifying [changes] (sign-in, restore).
  void setSession(Session? session) => _session = session;

  @override
  String? get idToken {
    final t = _session?.idToken;
    return (t == null || t.isEmpty) ? null : t;
  }

  @override
  bool get canRefresh => (_session?.refreshToken ?? '').isNotEmpty;

  /// Single-flight refresh: concurrent callers share one Cognito call.
  @override
  Future<String> refresh() => _inFlight ??= _doRefresh().whenComplete(() {
        _inFlight = null;
      });

  Future<String> _doRefresh() async {
    final current = _session;
    if (current == null || current.refreshToken.isEmpty) {
      throw const CognitoException(
          'NotAuthorizedException', 'No session to refresh.');
    }
    final fresh = await _cognito.refresh(current.refreshToken);
    _session = fresh;
    await _store.save(fresh);
    if (!_changes.isClosed) _changes.add(fresh);
    return fresh.idToken;
  }

  @override
  void onSessionExpired() {
    _session = null;
    unawaited(_store.clear());
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}
