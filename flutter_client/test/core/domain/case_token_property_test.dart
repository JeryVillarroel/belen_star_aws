import 'package:glados/glados.dart';
import 'package:belen_star/core/domain/reducers.dart';

final _expiry = DateTime.utc(2030, 1, 1);

CaseTokenEvent _event(int i) => switch (i) {
      0 => TokenConfirmed('tok$i', _expiry),
      1 => const SubmitCreated(),
      2 => const SubmitInvalid(),
      3 => const SubmitTokenRejected(),
      _ => const TokenExpiryReached(),
    };

void main() {
  final cfg = ExploreConfig(numRuns: 200);

  // Feature: flutter-web-client, Property 30: Case token lifecycle
  // **Validates: Requirements 10.11, 10.12, 10.13, 10.14, 10.15**
  Glados(any.list(any.intInRange(0, 5)), cfg).test(
      'token discarded after 201, 403 token error and expiry; kept after 400; '
      'form values kept until a 201', (codes) {
    const initialForm = {'name': 'Luna', 'zone': 'Centro'};
    var s = const CaseTokenState(formValues: initialForm);
    var created = false;
    var seenCreated = false;

    for (final c in codes) {
      final before = s;
      s = caseTokenReduce(s, _event(c));
      switch (c) {
        case 0:
          created = false; // a new token starts a new registration
          expect(s.token, 'tok0');
          expect(s.expiresAt, _expiry);
        case 1:
          created = true;
          seenCreated = true;
          expect(s.token, isNull);
          expect(s.formValues, isEmpty);
        case 2:
          expect(s.token, before.token);
          expect(s.formValues, before.formValues);
        case 3:
        case 4:
          expect(s.token, isNull);
          expect(s.formValues, before.formValues);
      }
      if (!seenCreated) {
        expect(s.formValues, initialForm);
        expect(s.needsCode, s.token == null);
      }
      expect(s.created, created);
    }
  });
}
