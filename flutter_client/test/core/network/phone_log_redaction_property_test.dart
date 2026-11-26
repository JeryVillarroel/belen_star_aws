
import 'package:glados/glados.dart';

import 'package:belen_star/core/network/log_redactor.dart';
import 'package:belen_star/core/util/phone_mask.dart';

const String _b64 =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';

String _rand(Random r, String alphabet, int len) =>
    List<String>.generate(len, (_) => alphabet[r.nextInt(alphabet.length)])
        .join();

String _phone(Random r) {
  final int n = 8 + r.nextInt(8); // 8..15 digits
  return '+${1 + r.nextInt(9)}${_rand(r, '0123456789', n - 1)}';
}

void main() {
  // Feature: flutter-web-client, Property 9: Phone masking and log redaction
  // **Validates: Requirements 4.10, 17.4**
  Glados(any.intInRange(0, 1 << 30), ExploreConfig(numRuns: 200))
      .test('maskPhone reveals only the last 4 digits', (seed) {
    final String phone = _phone(Random(seed));
    final String masked = maskPhone(phone);
    final String digits = phone.substring(1);

    expect(masked.length, phone.length);
    expect(masked.startsWith('+'), isTrue);
    expect(masked.endsWith(digits.substring(digits.length - 4)), isTrue);
    expect(masked.substring(1, masked.length - 4), matches(r'^\*+$'));
    expect(masked.contains(digits), isFalse);
  });

  // Feature: flutter-web-client, Property 9: Phone masking and log redaction
  // **Validates: Requirements 4.10, 17.4**
  Glados(any.intInRange(0, 1 << 30), ExploreConfig(numRuns: 200))
      .test('redact removes tokens, codes, Case_Token and full phones', (seed) {
    final Random r = Random(seed);
    final String idToken =
        'eyJ${_rand(r, _b64, 20)}.${_rand(r, _b64, 30)}.${_rand(r, _b64, 25)}';
    final String accessToken =
        'eyJ${_rand(r, _b64, 15)}.${_rand(r, _b64, 40)}.${_rand(r, _b64, 20)}';
    final String refreshToken = _rand(r, _b64, 24 + r.nextInt(40));
    final String caseToken = _rand(r, _b64, 20 + r.nextInt(40));
    final String code = _rand(r, '0123456789', 6);
    final String phone = _phone(r);

    final String line = 'POST /verify id_token=$idToken '
        'Authorization: Bearer $accessToken '
        '{"refresh_token":"$refreshToken","case_token":"$caseToken",'
        '"code":"$code","phone":"$phone"} sent to $phone with code $code '
        'case $caseToken';

    final String out = redact(line);
    for (final String secret in <String>[
      idToken,
      accessToken,
      refreshToken,
      caseToken,
      code,
      phone,
      phone.substring(1),
    ]) {
      expect(out.contains(secret), isFalse, reason: '"$secret" in "$out"');
    }
  });
}
