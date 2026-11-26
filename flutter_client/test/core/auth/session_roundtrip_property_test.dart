import 'package:belen_star/core/auth/session.dart';
import 'package:belen_star/core/auth/session_store.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:glados/glados.dart';

final DateTime _now = DateTime.utc(2025, 6, 1, 12);

void main() {
  // Feature: flutter-web-client, Property 13: Session round trip and restore decision
  // **Validates: Requirements 5.11, 17.2**
  Glados3(any.intInRange(-7200000, 7200000), any.letterOrDigits,
          any.letterOrDigits, ExploreConfig(numRuns: 200))
      .test('store/load round trip, restore decision, no secrets persisted',
          (offsetMs, idSuffix, refresh) async {
    final session = Session(
      idToken: 'i$idSuffix', // non-empty ID token
      accessToken: 'a$idSuffix',
      refreshToken: refresh, // may be empty
      expiresAt: _now.add(Duration(milliseconds: offsetMs)),
    );
    final kv = InMemoryKeyValueStore();
    final store = SessionStore(kv);

    await store.save(session);
    final loaded = await store.load();
    expect(loaded, session);

    // Only the session key exists; payload has token/expiry fields only.
    expect(kv.data.keys.toList(), [SessionStore.storageKey]);
    final raw = kv.data[SessionStore.storageKey]!.toLowerCase();
    expect(raw, isNot(contains('password')));
    expect(raw, isNot(contains('code')));
    expect(session.toJson().keys.toSet(),
        {'idToken', 'accessToken', 'refreshToken', 'expiresAt'});

    // Restore iff ID token unexpired or a refresh token exists.
    final unexpired = session.expiresAt.isAfter(_now.add(SessionStore.skew));
    final decision = SessionStore.decide(loaded, _now);
    expect(decision != RestoreDecision.none, unexpired || refresh.isNotEmpty);
    if (unexpired) expect(decision, RestoreDecision.useAsIs);

    await store.clear();
    expect(await store.load(), isNull);
    expect(SessionStore.decide(null, _now), RestoreDecision.none);
  });
}
