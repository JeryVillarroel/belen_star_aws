import 'dart:convert';

import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/storage/key_value_store.dart';

/// What to do with a stored Session on application start (Req 5.11).
enum RestoreDecision {
  /// No usable Session: show the public app.
  none,

  /// Access is still valid: use it as is.
  useAsIs,

  /// ID token expired but a refresh token exists: refresh first.
  refresh,
}

/// Persists the [Session] as JSON under one key (Req 17.2).
/// Only tokens and expiry are stored; never a password.
class SessionStore {
  SessionStore(this._store);

  static const String storageKey = 'bs.session';

  /// Tokens this close to expiry are treated as expired.
  static const Duration skew = Duration(seconds: 30);

  final KeyValueStore _store;

  Future<void> save(Session session) =>
      _store.write(storageKey, jsonEncode(session.toJson()));

  /// Returns the stored Session, or null when absent or corrupt.
  Future<Session?> load() async {
    final raw = await _store.read(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final s = Session.fromJson(Map<String, dynamic>.from(json));
      if (s.idToken.isEmpty && s.refreshToken.isEmpty) return null;
      return s;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() => _store.remove(storageKey);

  /// Pure decision: valid token, refreshable, or nothing.
  static RestoreDecision decide(Session? session, DateTime now) {
    if (session == null) return RestoreDecision.none;
    if (session.idToken.isNotEmpty &&
        session.expiresAt.isAfter(now.add(skew))) {
      return RestoreDecision.useAsIs;
    }
    if (session.refreshToken.isNotEmpty) return RestoreDecision.refresh;
    return RestoreDecision.none;
  }
}
